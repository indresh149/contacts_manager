import '../contact_validator.dart';
import '../entities/contact.dart';
import '../entities/contact_draft.dart';
import '../entities/page_result.dart';
import '../entities/sync_summary.dart';
import '../repositories/contacts_repository.dart';

class WatchContacts {
  const WatchContacts(this._repo);
  final ContactsRepository _repo;

  Stream<List<Contact>> call({required String query, required int limit}) =>
      _repo.watchContacts(query: query.trim(), limit: limit);
}

class FetchContactsPage {
  const FetchContactsPage(this._repo);
  final ContactsRepository _repo;

  Future<PageResult> call({required String query, required int skip, required int limit}) =>
      _repo.fetchPage(query: query.trim(), skip: skip, limit: limit);
}

class WatchContact {
  const WatchContact(this._repo);
  final ContactsRepository _repo;

  Stream<Contact?> call(String id) => _repo.watchContact(id);
}

class RefreshContact {
  const RefreshContact(this._repo);
  final ContactsRepository _repo;

  Future<void> call(String id) => _repo.refreshContact(id);
}

class InvalidContactException implements Exception {
  const InvalidContactException();
}

/// Validates, then creates (when [isNew]) or updates a contact.
class SaveContact {
  const SaveContact(this._repo);
  final ContactsRepository _repo;

  Future<Contact> call({
    required String id,
    required ContactDraft draft,
    required bool isNew,
  }) {
    final clean = draft.trimmed();
    if (!ContactValidator.isValid(clean.firstName, clean.lastName, clean.email, clean.phone)) {
      throw const InvalidContactException();
    }
    return isNew ? _repo.createContact(id, clean) : _repo.updateContact(id, clean);
  }
}

class DeleteContact {
  const DeleteContact(this._repo);
  final ContactsRepository _repo;

  Future<void> call(String id) => _repo.deleteContact(id);
}

class WatchSyncSummary {
  const WatchSyncSummary(this._repo);
  final ContactsRepository _repo;

  Stream<SyncSummary> call() => _repo.watchSyncSummary();
}

class RetryFailedSync {
  const RetryFailedSync(this._repo);
  final ContactsRepository _repo;

  Future<void> call() => _repo.retryFailed();
}
