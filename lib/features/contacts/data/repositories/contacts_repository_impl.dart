import 'dart:async';

import '../../../../core/connectivity/connectivity_service.dart';
import '../../../../core/error/failures.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_draft.dart';
import '../../domain/entities/page_result.dart';
import '../../domain/entities/sync_summary.dart';
import '../../domain/repositories/contacts_repository.dart';
import '../datasources/contacts_local_data_source.dart';
import '../datasources/contacts_remote_data_source.dart';
import '../models/contact_dto.dart';
import '../models/outbox_entry.dart';

class ContactsRepositoryImpl implements ContactsRepository {
  ContactsRepositoryImpl({
    required this._local,
    required this._remote,
    required this._connectivity,
  });

  final ContactsLocalDataSource _local;
  final ContactsRemoteDataSource _remote;
  final ConnectivityService _connectivity;

  @override
  Stream<List<Contact>> watchContacts({required String query, required int limit}) =>
      _watch(() => _local.queryContacts(query: query, limit: limit));

  @override
  Stream<Contact?> watchContact(String id) => _watch(() => _local.getContact(id)).distinct();

  @override
  Stream<SyncSummary> watchSyncSummary() => _watch(_local.syncSummary).distinct();

  @override
  Future<PageResult> fetchPage({required String query, required int skip, required int limit}) async {
    if (!await _connectivity.isOnline) throw const NetworkFailure();
    final page = await _remote.fetchUsers(skip: skip, limit: limit, query: query);
    await _local.mergeRemoteContacts(page.users.map((u) => u.toEntity()).toList());
    return PageResult(fetched: page.users.length, total: page.total);
  }

  @override
  Future<void> refreshContact(String id) async {
    final current = await _local.getContact(id);
    final remoteId = current?.remoteId;
    // Only server-origin rows with no local changes can be refreshed.
    if (current == null ||
        remoteId == null ||
        current.id != ContactDto.localIdFor(remoteId) ||
        current.syncStatus != SyncStatus.synced ||
        !await _connectivity.isOnline) {
      return;
    }
    try {
      final dto = await _remote.fetchUser(remoteId);
      await _local.mergeRemoteContacts([dto.toEntity()]);
    } on AppFailure {
      // Best effort: the cached copy is still valid.
    }
  }

  @override
  Future<Contact> createContact(String id, ContactDraft draft) async {
    final contact = Contact(
      id: id,
      firstName: draft.firstName,
      lastName: draft.lastName,
      email: draft.email,
      phone: draft.phone,
      company: draft.company,
      jobTitle: draft.jobTitle,
      city: draft.city,
      syncStatus: SyncStatus.pending,
    );
    await _local.saveContact(contact, OutboxOperation.create);
    return (await _local.getContact(id)) ?? contact;
  }

  @override
  Future<Contact> updateContact(String id, ContactDraft draft) async {
    final existing = await _local.getContact(id);
    if (existing == null) throw const NotFoundFailure('This contact was deleted');
    final updated = existing.copyWith(
      firstName: draft.firstName,
      lastName: draft.lastName,
      email: draft.email,
      phone: draft.phone,
      company: draft.company,
      jobTitle: draft.jobTitle,
      city: draft.city,
      syncStatus: SyncStatus.pending,
      clearSyncError: true,
    );
    await _local.saveContact(updated, OutboxOperation.update);
    return updated;
  }

  @override
  Future<void> deleteContact(String id) => _local.deleteContact(id);

  @override
  Future<void> retryFailed() => _local.retryFailed();

  /// Re-runs [read] whenever the local store changes. Only the result of the
  /// most recent read is emitted, so out-of-order completions can't publish
  /// stale data.
  Stream<T> _watch<T>(Future<T> Function() read) {
    late StreamController<T> controller;
    StreamSubscription<void>? sub;
    var latest = 0;

    Future<void> emit() async {
      final ticket = ++latest;
      try {
        final value = await read();
        if (ticket == latest && !controller.isClosed) controller.add(value);
      } catch (e, st) {
        if (ticket == latest && !controller.isClosed) controller.addError(e, st);
      }
    }

    controller = StreamController<T>(
      onListen: () {
        sub = _local.changes.listen((_) => emit());
        emit();
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }
}
