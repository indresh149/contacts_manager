import 'package:contacts_manager/features/contacts/data/datasources/contacts_local_data_source.dart';
import 'package:contacts_manager/features/contacts/data/models/outbox_entry.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/test_helpers.dart';

void main() {
  late Database db;
  late TestClock clock;
  late SqfliteContactsLocalDataSource local;

  const draft = Contact(
    id: 'local-1',
    firstName: 'Ada',
    lastName: 'Lovelace',
    email: 'ada@x.io',
    phone: '+44 1234 5678',
  );

  setUp(() async {
    db = await openTestDatabase();
    clock = TestClock();
    local = SqfliteContactsLocalDataSource(db, clock: clock.call);
  });

  tearDown(() async {
    await local.close();
    await db.close();
  });

  Future<List<OutboxEntry>> outbox() => local.dueOperations(DateTime(2100));

  group('queries', () {
    test('search matches full name and email, case-insensitive, escapes wildcards', () async {
      await local.mergeRemoteContacts([
        remoteUser(1, first: 'Emily', last: 'Johnson').toEntity(),
        remoteUser(2, first: 'Michael', last: 'Williams').toEntity(),
        const Contact(id: 'r_3', remoteId: 3, firstName: '100%', email: 'percent@x.io'),
      ]);

      expect((await local.queryContacts(query: 'emily1 johN', limit: 10)).map((c) => c.id), ['r_1']);
      expect((await local.queryContacts(query: 'user2@', limit: 10)).map((c) => c.id), ['r_2']);
      expect((await local.queryContacts(query: '%', limit: 10)).map((c) => c.id), ['r_3']);
      expect(await local.queryContacts(query: '', limit: 2), hasLength(2));
    });

    test('locally created contacts are listed first, newest on top', () async {
      await local.mergeRemoteContacts([remoteUser(1).toEntity()]);
      await local.saveContact(draft, OutboxOperation.create);
      clock.advance(const Duration(seconds: 1));
      await local.saveContact(const Contact(id: 'local-2', firstName: 'Grace'), OutboxOperation.create);

      final ids = (await local.queryContacts(query: '', limit: 10)).map((c) => c.id);
      expect(ids, ['local-2', 'local-1', 'r_1']);
    });
  });

  group('merge from server', () {
    test('does not overwrite local edits or resurrect deleted rows', () async {
      await local.mergeRemoteContacts([remoteUser(1).toEntity(), remoteUser(2).toEntity()]);
      final edited = (await local.getContact('r_1'))!.copyWith(firstName: 'Edited');
      await local.saveContact(edited, OutboxOperation.update);
      await local.deleteContact('r_2');

      await local.mergeRemoteContacts([remoteUser(1).toEntity(), remoteUser(2).toEntity()]);

      expect((await local.getContact('r_1'))!.firstName, 'Edited');
      expect(await local.getContact('r_2'), isNull);
    });
  });

  group('outbox coalescing', () {
    test('create is idempotent for the same id (double-tap save)', () async {
      await local.saveContact(draft, OutboxOperation.create);
      await local.saveContact(draft.copyWith(firstName: 'Twice'), OutboxOperation.create);

      expect(await outbox(), hasLength(1));
      expect((await local.getContact('local-1'))!.firstName, 'Ada');
    });

    test('create then edit before sync keeps a single create with the new data', () async {
      await local.saveContact(draft, OutboxOperation.create);
      await local.saveContact(draft.copyWith(firstName: 'Augusta'), OutboxOperation.update);

      final ops = await outbox();
      expect(ops.single.operation, OutboxOperation.create);
      expect((await local.getContact('local-1'))!.firstName, 'Augusta');
    });

    test('create then delete before sync removes the contact and all its work', () async {
      await local.saveContact(draft, OutboxOperation.create);
      await local.deleteContact('local-1');

      expect(await outbox(), isEmpty);
      expect(await local.getContact('local-1', includeDeleted: true), isNull);
      expect((await local.syncSummary()).pending, 0);
    });

    test('edit then delete a server contact leaves only the delete', () async {
      await local.mergeRemoteContacts([remoteUser(7).toEntity()]);
      final c = (await local.getContact('r_7'))!;
      await local.saveContact(c.copyWith(firstName: 'X'), OutboxOperation.update);
      await local.saveContact(c.copyWith(firstName: 'Y'), OutboxOperation.update);
      expect(await outbox(), hasLength(1));

      await local.deleteContact('r_7');

      expect((await outbox()).single.operation, OutboxOperation.delete);
      expect(await local.getContact('r_7'), isNull, reason: 'hidden immediately');
      expect(await local.getContact('r_7', includeDeleted: true), isNotNull, reason: 'tombstone kept');
    });

    test('delete while the create is in flight queues a delete behind it', () async {
      await local.saveContact(draft, OutboxOperation.create);
      final create = (await outbox()).single;
      await local.markInFlight(create);

      await local.deleteContact('local-1');

      final all = await db.query('outbox', orderBy: 'id');
      expect(all.map((r) => r['operation']), ['create', 'delete']);
    });

    test('only the head operation per contact is due', () async {
      await local.saveContact(draft, OutboxOperation.create);
      final create = (await outbox()).single;
      await local.markInFlight(create);
      await local.saveContact(draft.copyWith(firstName: 'B'), OutboxOperation.update);

      expect(await local.dueOperations(clock()), isEmpty, reason: 'create still in flight');

      await local.completeOperation(create, remoteId: 209);
      final next = await local.dueOperations(clock());
      expect(next.single.operation, OutboxOperation.update);
      expect((await local.getContact('local-1'))!.remoteId, 209);
      expect((await local.getContact('local-1'))!.syncStatus, SyncStatus.pending);
    });

    test('completing the last operation marks the contact synced', () async {
      await local.saveContact(draft, OutboxOperation.create);
      await local.completeOperation((await outbox()).single, remoteId: 209);

      final c = (await local.getContact('local-1'))!;
      expect(c.syncStatus, SyncStatus.synced);
      expect((await local.syncSummary()).pending, 0);
    });

    test('a new edit un-parks a failed operation', () async {
      await local.saveContact(draft, OutboxOperation.create);
      await local.failOperation((await outbox()).single, attempts: 5, error: 'boom');
      expect((await local.syncSummary()).failed, 1);
      expect((await local.getContact('local-1'))!.syncStatus, SyncStatus.failed);

      await local.saveContact(draft.copyWith(firstName: 'Again'), OutboxOperation.update);

      final ops = await local.dueOperations(clock());
      expect(ops.single.attempts, 0);
      expect((await local.syncSummary()).failed, 0);
    });
  });
}
