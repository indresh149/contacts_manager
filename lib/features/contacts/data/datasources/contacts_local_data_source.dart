import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/clock.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_summary.dart';
import '../models/outbox_entry.dart';
import 'app_database.dart';

/// Local store: the single source of truth for the UI, plus the sync outbox.
abstract interface class ContactsLocalDataSource {
  /// Fires after any write to contacts or the outbox.
  Stream<void> get changes;

  /// Fires when the user queues new work (or asks to retry) so the sync
  /// engine can wake up. Not fired by the engine's own bookkeeping.
  Stream<void> get outboxChanges;

  Future<List<Contact>> queryContacts({required String query, required int limit});

  Future<Contact?> getContact(String id, {bool includeDeleted = false});

  /// Upserts server rows, skipping anything the user changed locally.
  Future<void> mergeRemoteContacts(List<Contact> contacts);

  /// Writes [contact] and queues [operation] (create or update), coalescing
  /// with operations already waiting for the same contact.
  Future<void> saveContact(Contact contact, OutboxOperation operation);

  /// Optimistically removes the contact from the list and queues a delete.
  Future<void> deleteContact(String id);

  Future<SyncSummary> syncSummary();

  /// Head-of-line operation per contact that is due by [now], oldest first.
  Future<List<OutboxEntry>> dueOperations(DateTime now);

  /// Earliest scheduled retry among head operations, if any.
  Future<DateTime?> nextAttemptAt();

  Future<void> markInFlight(OutboxEntry op);

  /// Removes [op] from the outbox; marks the contact synced when it was the
  /// last one. [remoteId] is stored when a create assigned one.
  Future<void> completeOperation(OutboxEntry op, {int? remoteId});

  /// Transient failure: keep the op, try again at [nextAttemptAt].
  Future<void> rescheduleOperation(
    OutboxEntry op, {
    required int attempts,
    required DateTime nextAttemptAt,
    required String error,
  });

  /// Back to pending without counting an attempt (e.g. the device went offline).
  Future<void> releaseOperation(OutboxEntry op);

  /// Gives up on [op]; it stays parked until [retryFailed].
  Future<void> failOperation(OutboxEntry op, {required int attempts, required String error});

  /// Recovers operations left in flight by a killed app.
  Future<void> resetInFlight();

  Future<void> retryFailed();

  Future<void> close();
}

class SqfliteContactsLocalDataSource implements ContactsLocalDataSource {
  SqfliteContactsLocalDataSource(this._db, {this._clock = DateTime.now});

  final Database _db;
  final Clock _clock;
  final _changes = StreamController<void>.broadcast();
  final _outboxChanges = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Stream<void> get outboxChanges => _outboxChanges.stream;

  void _notify({bool outbox = false}) {
    if (!_changes.isClosed) _changes.add(null);
    if (outbox && !_outboxChanges.isClosed) _outboxChanges.add(null);
  }

  int get _nowMs => _clock().millisecondsSinceEpoch;

  // ---------------------------------------------------------------- contacts

  @override
  Future<List<Contact>> queryContacts({required String query, required int limit}) async {
    final where = StringBuffer('is_deleted = 0');
    final args = <Object?>[];
    if (query.isNotEmpty) {
      final pattern = '%${_escapeLike(query)}%';
      where.write(
        " AND ((first_name || ' ' || last_name) LIKE ? ESCAPE '\\'"
        " OR email LIKE ? ESCAPE '\\')",
      );
      args.addAll([pattern, pattern]);
    }
    final rows = await _db.query(
      Tables.contacts,
      where: where.toString(),
      whereArgs: args,
      orderBy: 'sort_key ASC, id ASC',
      limit: limit,
    );
    return rows.map(_toContact).toList();
  }

  @override
  Future<Contact?> getContact(String id, {bool includeDeleted = false}) async {
    final rows = await _db.query(
      Tables.contacts,
      where: includeDeleted ? 'id = ?' : 'id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _toContact(rows.first);
  }

  @override
  Future<void> mergeRemoteContacts(List<Contact> contacts) async {
    if (contacts.isEmpty) return;
    await _db.transaction((txn) async {
      for (final c in contacts) {
        final existing = await txn.query(
          Tables.contacts,
          columns: ['locally_modified', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [c.id],
          limit: 1,
        );
        // Local changes (edits, deletes, unsynced work) win over a server
        // snapshot. See README "Conflict handling".
        if (existing.isNotEmpty &&
            (existing.first['locally_modified'] == 1 || existing.first['is_deleted'] == 1)) {
          continue;
        }
        await txn.insert(
          Tables.contacts,
          {
            ..._contactColumns(c),
            'sort_key': c.remoteId ?? 0,
            'sync_status': SyncStatus.synced.name,
            'sync_error': null,
            'is_deleted': 0,
            'locally_modified': 0,
            'updated_at': _nowMs,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    _notify();
  }

  @override
  Future<void> saveContact(Contact contact, OutboxOperation operation) async {
    assert(operation != OutboxOperation.delete, 'Use deleteContact');
    var changed = false;
    await _db.transaction((txn) async {
      final existing = await txn.query(
        Tables.contacts,
        columns: ['is_deleted'],
        where: 'id = ?',
        whereArgs: [contact.id],
        limit: 1,
      );

      if (operation == OutboxOperation.create) {
        // Idempotent: a second submit with the same id is a no-op.
        if (existing.isNotEmpty) return;
        await txn.insert(Tables.contacts, {
          ..._contactColumns(contact),
          // Newest local contacts first, ahead of server rows (positive keys).
          'sort_key': -_nowMs,
          'sync_status': SyncStatus.pending.name,
          'sync_error': null,
          'is_deleted': 0,
          'locally_modified': 1,
          'updated_at': _nowMs,
        });
        await _enqueue(txn, contact.id, OutboxOperation.create);
        changed = true;
        return;
      }

      if (existing.isEmpty || existing.first['is_deleted'] == 1) return;
      await txn.update(
        Tables.contacts,
        {
          ..._contactColumns(contact),
          'sync_status': SyncStatus.pending.name,
          'sync_error': null,
          'locally_modified': 1,
          'updated_at': _nowMs,
        },
        where: 'id = ?',
        whereArgs: [contact.id],
      );

      // A fresh edit is a fresh intent: un-park failed work for this contact.
      await txn.update(
        Tables.outbox,
        {'state': OutboxState.pending.name, 'attempts': 0, 'next_attempt_at': _nowMs, 'last_error': null},
        where: 'contact_id = ? AND state = ?',
        whereArgs: [contact.id, OutboxState.failed.name],
      );

      // Payload is read at send time, so a waiting create/update already
      // carries this edit. Only append when nothing is waiting (or the
      // waiting op is already on the wire with the old payload).
      final waiting = await txn.query(
        Tables.outbox,
        columns: ['id'],
        where: 'contact_id = ? AND state != ? AND operation IN (?, ?)',
        whereArgs: [
          contact.id,
          OutboxState.inFlight.name,
          OutboxOperation.create.name,
          OutboxOperation.update.name,
        ],
        limit: 1,
      );
      if (waiting.isEmpty) await _enqueue(txn, contact.id, OutboxOperation.update);
      changed = true;
    });
    if (changed) _notify(outbox: true);
  }

  @override
  Future<void> deleteContact(String id) async {
    var changed = false;
    await _db.transaction((txn) async {
      final rows = await txn.query(
        Tables.contacts,
        columns: ['remote_id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) return;

      final inFlight = Sqflite.firstIntValue(await txn.rawQuery(
            'SELECT COUNT(*) FROM ${Tables.outbox} WHERE contact_id = ? AND state = ?',
            [id, OutboxState.inFlight.name],
          )) ??
          0;

      // Anything not yet sent is superseded by the delete.
      await txn.delete(
        Tables.outbox,
        where: 'contact_id = ? AND state != ?',
        whereArgs: [id, OutboxState.inFlight.name],
      );

      if (rows.first['remote_id'] == null && inFlight == 0) {
        // Created offline and never reached the server: nothing to tell it.
        await txn.delete(Tables.contacts, where: 'id = ?', whereArgs: [id]);
      } else {
        // Keep a tombstone: it hides the row, carries the remote id for the
        // DELETE call, and stops a later page fetch from resurrecting it.
        await txn.update(
          Tables.contacts,
          {
            'is_deleted': 1,
            'locally_modified': 1,
            'sync_status': SyncStatus.pending.name,
            'sync_error': null,
            'updated_at': _nowMs,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        await _enqueue(txn, id, OutboxOperation.delete);
      }
      changed = true;
    });
    if (changed) _notify(outbox: true);
  }

  // ------------------------------------------------------------------ outbox

  @override
  Future<SyncSummary> syncSummary() async {
    final rows = await _db.rawQuery(
      'SELECT '
      'SUM(CASE WHEN state != ? THEN 1 ELSE 0 END) AS pending, '
      'SUM(CASE WHEN state = ? THEN 1 ELSE 0 END) AS failed '
      'FROM ${Tables.outbox}',
      [OutboxState.failed.name, OutboxState.failed.name],
    );
    final row = rows.first;
    return SyncSummary(
      pending: (row['pending'] as int?) ?? 0,
      failed: (row['failed'] as int?) ?? 0,
    );
  }

  static const _isHeadOfLine =
      'o.id = (SELECT MIN(i.id) FROM ${Tables.outbox} i WHERE i.contact_id = o.contact_id)';

  @override
  Future<List<OutboxEntry>> dueOperations(DateTime now) async {
    final rows = await _db.rawQuery(
      'SELECT o.* FROM ${Tables.outbox} o '
      'WHERE o.state = ? AND o.next_attempt_at <= ? AND $_isHeadOfLine '
      'ORDER BY o.id ASC',
      [OutboxState.pending.name, now.millisecondsSinceEpoch],
    );
    return rows.map(_toEntry).toList();
  }

  @override
  Future<DateTime?> nextAttemptAt() async {
    final value = Sqflite.firstIntValue(await _db.rawQuery(
      'SELECT MIN(o.next_attempt_at) FROM ${Tables.outbox} o WHERE o.state = ? AND $_isHeadOfLine',
      [OutboxState.pending.name],
    ));
    return value == null ? null : DateTime.fromMillisecondsSinceEpoch(value);
  }

  @override
  Future<void> markInFlight(OutboxEntry op) async {
    await _db.update(
      Tables.outbox,
      {'state': OutboxState.inFlight.name},
      where: 'id = ?',
      whereArgs: [op.id],
    );
  }

  @override
  Future<void> completeOperation(OutboxEntry op, {int? remoteId}) async {
    await _db.transaction((txn) async {
      await txn.delete(Tables.outbox, where: 'id = ?', whereArgs: [op.id]);
      if (remoteId != null) {
        await txn.update(
          Tables.contacts,
          {'remote_id': remoteId},
          where: 'id = ?',
          whereArgs: [op.contactId],
        );
      }
      final remaining = Sqflite.firstIntValue(await txn.rawQuery(
            'SELECT COUNT(*) FROM ${Tables.outbox} WHERE contact_id = ?',
            [op.contactId],
          )) ??
          0;
      if (remaining == 0) {
        await txn.update(
          Tables.contacts,
          {'sync_status': SyncStatus.synced.name, 'sync_error': null},
          where: 'id = ?',
          whereArgs: [op.contactId],
        );
      }
    });
    _notify();
  }

  @override
  Future<void> rescheduleOperation(
    OutboxEntry op, {
    required int attempts,
    required DateTime nextAttemptAt,
    required String error,
  }) async {
    await _db.transaction((txn) async {
      await txn.update(
        Tables.outbox,
        {
          'state': OutboxState.pending.name,
          'attempts': attempts,
          'next_attempt_at': nextAttemptAt.millisecondsSinceEpoch,
          'last_error': error,
        },
        where: 'id = ?',
        whereArgs: [op.id],
      );
      await txn.update(
        Tables.contacts,
        {'sync_status': SyncStatus.pending.name, 'sync_error': error},
        where: 'id = ?',
        whereArgs: [op.contactId],
      );
    });
    _notify();
  }

  @override
  Future<void> releaseOperation(OutboxEntry op) async {
    await _db.update(
      Tables.outbox,
      {'state': OutboxState.pending.name},
      where: 'id = ? AND state = ?',
      whereArgs: [op.id, OutboxState.inFlight.name],
    );
  }

  @override
  Future<void> failOperation(OutboxEntry op, {required int attempts, required String error}) async {
    await _db.transaction((txn) async {
      await txn.update(
        Tables.outbox,
        {'state': OutboxState.failed.name, 'attempts': attempts, 'last_error': error},
        where: 'id = ?',
        whereArgs: [op.id],
      );
      await txn.update(
        Tables.contacts,
        {'sync_status': SyncStatus.failed.name, 'sync_error': error},
        where: 'id = ?',
        whereArgs: [op.contactId],
      );
    });
    _notify();
  }

  @override
  Future<void> resetInFlight() async {
    await _db.update(
      Tables.outbox,
      {'state': OutboxState.pending.name},
      where: 'state = ?',
      whereArgs: [OutboxState.inFlight.name],
    );
  }

  @override
  Future<void> retryFailed() async {
    await _db.transaction((txn) async {
      await txn.update(
        Tables.outbox,
        {'state': OutboxState.pending.name, 'attempts': 0, 'next_attempt_at': _nowMs},
        where: 'state = ?',
        whereArgs: [OutboxState.failed.name],
      );
      await txn.update(
        Tables.contacts,
        {'sync_status': SyncStatus.pending.name},
        where: 'sync_status = ?',
        whereArgs: [SyncStatus.failed.name],
      );
    });
    _notify(outbox: true);
  }

  @override
  Future<void> close() async {
    await _changes.close();
    await _outboxChanges.close();
  }

  // ----------------------------------------------------------------- helpers

  Future<void> _enqueue(Transaction txn, String contactId, OutboxOperation op) async {
    await txn.insert(Tables.outbox, {
      'contact_id': contactId,
      'operation': op.name,
      'state': OutboxState.pending.name,
      'attempts': 0,
      'next_attempt_at': _nowMs,
      'created_at': _nowMs,
    });
  }

  static String _escapeLike(String input) =>
      input.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

  static Map<String, Object?> _contactColumns(Contact c) => {
        'id': c.id,
        'remote_id': c.remoteId,
        'first_name': c.firstName,
        'last_name': c.lastName,
        'email': c.email,
        'phone': c.phone,
        'image_url': c.imageUrl,
        'company': c.company,
        'job_title': c.jobTitle,
        'city': c.city,
        'address': c.address,
        'country': c.country,
        'birth_date': c.birthDate,
      };

  static Contact _toContact(Map<String, Object?> r) => Contact(
        id: r['id']! as String,
        remoteId: r['remote_id'] as int?,
        firstName: r['first_name']! as String,
        lastName: r['last_name']! as String,
        email: r['email']! as String,
        phone: r['phone']! as String,
        imageUrl: r['image_url'] as String?,
        company: r['company']! as String,
        jobTitle: r['job_title']! as String,
        city: r['city']! as String,
        address: r['address']! as String,
        country: r['country']! as String,
        birthDate: r['birth_date']! as String,
        syncStatus: SyncStatus.values.byName(r['sync_status']! as String),
        syncError: r['sync_error'] as String?,
      );

  static OutboxEntry _toEntry(Map<String, Object?> r) => OutboxEntry(
        id: r['id']! as int,
        contactId: r['contact_id']! as String,
        operation: OutboxOperation.values.byName(r['operation']! as String),
        state: OutboxState.values.byName(r['state']! as String),
        attempts: r['attempts']! as int,
        nextAttemptAt: DateTime.fromMillisecondsSinceEpoch(r['next_attempt_at']! as int),
        lastError: r['last_error'] as String?,
      );
}
