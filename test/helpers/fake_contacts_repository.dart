import 'dart:async';

import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact_draft.dart';
import 'package:contacts_manager/features/contacts/domain/entities/page_result.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_summary.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';

/// In-memory repository for widget tests.
class FakeContactsRepository implements ContactsRepository {
  FakeContactsRepository({List<Contact> seed = const [], this.fetchFailure, this.remote = const []})
    : _contacts = [...seed];

  final List<Contact> _contacts;
  final List<Contact> remote;
  AppFailure? fetchFailure;
  int createCalls = 0;
  final _changes = StreamController<void>.broadcast();

  List<Contact> get contacts => List.unmodifiable(_contacts);

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Stream<List<Contact>> watchContacts({required String query, required int limit}) => _watch(() {
    final q = query.toLowerCase();
    return _contacts
        .where((c) => q.isEmpty || c.fullName.toLowerCase().contains(q) || c.email.toLowerCase().contains(q))
        .take(limit)
        .toList();
  });

  @override
  Stream<Contact?> watchContact(String id) => _watch(() => _contacts.where((c) => c.id == id).firstOrNull);

  @override
  Future<PageResult> fetchPage({required String query, required int skip, required int limit}) async {
    final failure = fetchFailure;
    if (failure != null) throw failure;
    final page = remote.skip(skip).take(limit).toList();
    for (final c in page) {
      if (!_contacts.any((e) => e.id == c.id)) _contacts.add(c);
    }
    _changes.add(null);
    return PageResult(fetched: page.length, total: remote.length);
  }

  @override
  Future<void> refreshContact(String id) async {}

  @override
  Future<Contact> createContact(String id, ContactDraft draft) async {
    createCalls++;
    // Simulate a slow write so a second tap lands while the first is running.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final existing = _contacts.where((c) => c.id == id).firstOrNull;
    if (existing != null) return existing;
    final c = Contact(
      id: id,
      firstName: draft.firstName,
      lastName: draft.lastName,
      email: draft.email,
      phone: draft.phone,
      syncStatus: SyncStatus.pending,
    );
    _contacts.insert(0, c);
    _changes.add(null);
    return c;
  }

  @override
  Future<Contact> updateContact(String id, ContactDraft draft) async {
    final i = _contacts.indexWhere((c) => c.id == id);
    final updated = _contacts[i].copyWith(firstName: draft.firstName, email: draft.email, phone: draft.phone);
    _contacts[i] = updated;
    _changes.add(null);
    return updated;
  }

  @override
  Future<void> deleteContact(String id) async {
    _contacts.removeWhere((c) => c.id == id);
    _changes.add(null);
  }

  @override
  Stream<SyncSummary> watchSyncSummary() => _watch(() => const SyncSummary());

  @override
  Future<void> retryFailed() async {}
}
