import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/core_providers.dart';
import 'data/datasources/contacts_local_data_source.dart';
import 'data/datasources/contacts_remote_data_source.dart';
import 'data/repositories/contacts_repository_impl.dart';
import 'data/sync/sync_engine.dart';
import 'domain/repositories/contacts_repository.dart';
import 'domain/usecases/contact_usecases.dart';

final contactsLocalDataSourceProvider = Provider<ContactsLocalDataSource>((ref) {
  final local = SqfliteContactsLocalDataSource(
    ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  );
  ref.onDispose(local.close);
  return local;
});

final contactsRemoteDataSourceProvider = Provider<ContactsRemoteDataSource>(
  (ref) => DioContactsRemoteDataSource(ref.watch(dioProvider)),
);

final contactsRepositoryProvider = Provider<ContactsRepository>(
  (ref) => ContactsRepositoryImpl(
    local: ref.watch(contactsLocalDataSourceProvider),
    remote: ref.watch(contactsRemoteDataSourceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  ),
);

/// Kept alive by the app root; starts draining the outbox immediately.
final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    local: ref.watch(contactsLocalDataSourceProvider),
    remote: ref.watch(contactsRemoteDataSourceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
    clock: ref.watch(clockProvider),
  );
  engine.start();
  ref.onDispose(engine.dispose);
  return engine;
});

final watchContactsProvider = Provider((ref) => WatchContacts(ref.watch(contactsRepositoryProvider)));
final fetchContactsPageProvider = Provider((ref) => FetchContactsPage(ref.watch(contactsRepositoryProvider)));
final watchContactProvider = Provider((ref) => WatchContact(ref.watch(contactsRepositoryProvider)));
final refreshContactProvider = Provider((ref) => RefreshContact(ref.watch(contactsRepositoryProvider)));
final saveContactProvider = Provider((ref) => SaveContact(ref.watch(contactsRepositoryProvider)));
final deleteContactProvider = Provider((ref) => DeleteContact(ref.watch(contactsRepositoryProvider)));
final watchSyncSummaryProvider = Provider((ref) => WatchSyncSummary(ref.watch(contactsRepositoryProvider)));
final retryFailedSyncProvider = Provider((ref) => RetryFailedSync(ref.watch(contactsRepositoryProvider)));
