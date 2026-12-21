import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/data/datasources/contacts_local_data_source.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';
import 'package:contacts_manager/features/contacts/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact_draft.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_summary.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/test_helpers.dart';

void main() {
  late Database db;
  late FakeConnectivity connectivity;
  late MockRemote remote;
  late SqfliteContactsLocalDataSource local;
  late ContactsRepositoryImpl repo;

  setUpAll(registerFallbacks);

  setUp(() async {
    db = await openTestDatabase();
    connectivity = FakeConnectivity();
    remote = MockRemote();
    local = SqfliteContactsLocalDataSource(db);
    repo = ContactsRepositoryImpl(local: local, remote: remote, connectivity: connectivity);
  });

  tearDown(() async {
    await local.close();
    await db.close();
  });

  group('fetchPage', () {
    test('writes the remote page into the local store, which feeds the UI', () async {
      when(() => remote.fetchUsers(skip: 0, limit: 2, query: ''))
          .thenAnswer((_) async => RemoteUsersPage(users: [remoteUser(1), remoteUser(2)], total: 208));

      final emissions = repo.watchContacts(query: '', limit: 10);
      final expectation = expectLater(
        emissions.map((l) => l.length),
        emitsThrough(2),
      );

      final result = await repo.fetchPage(query: '', skip: 0, limit: 2);

      expect(result.total, 208);
      expect(result.fetched, 2);
      await expectation;
    });

    test('offline: throws NetworkFailure without touching the network, cache still readable', () async {
      await local.mergeRemoteContacts([remoteUser(1).toEntity()]);
      connectivity.online = false;

      await expectLater(
        repo.fetchPage(query: '', skip: 0, limit: 30),
        throwsA(isA<NetworkFailure>()),
      );
      verifyZeroInteractions(remote);

      // Offline search runs against the local database.
      final results = await repo.watchContacts(query: 'user1@', limit: 30).first;
      expect(results.single.id, 'r_1');
    });

    test('propagates typed failures and leaves the cache untouched', () async {
      await local.mergeRemoteContacts([remoteUser(1).toEntity()]);
      when(() => remote.fetchUsers(skip: 30, limit: 30, query: ''))
          .thenThrow(const TimeoutFailure());

      await expectLater(
        repo.fetchPage(query: '', skip: 30, limit: 30),
        throwsA(isA<TimeoutFailure>()),
      );
      expect(await local.queryContacts(query: '', limit: 30), hasLength(1));
    });
  });

  group('mutations are local-first', () {
    test('create, update and delete never call the network directly', () async {
      final created = await repo.createContact(
        'id-1',
        const ContactDraft(firstName: 'Ada', email: 'ada@x.io', phone: '+44 1234 5678'),
      );
      expect(created.syncStatus, SyncStatus.pending);

      final updated = await repo.updateContact(
        'id-1',
        const ContactDraft(firstName: 'Augusta', email: 'ada@x.io', phone: '+44 1234 5678'),
      );
      expect(updated.firstName, 'Augusta');
      expect(await repo.watchSyncSummary().first, const SyncSummary(pending: 1));

      await repo.deleteContact('id-1');
      expect(await repo.watchContact('id-1').first, isNull);
      verifyZeroInteractions(remote);
    });

    test('updating a deleted contact is rejected', () async {
      await expectLater(
        repo.updateContact('missing', const ContactDraft(firstName: 'X')),
        throwsA(isA<NotFoundFailure>()),
      );
    });
  });

  group('refreshContact', () {
    test('skips contacts with local changes', () async {
      await repo.createContact('id-1', const ContactDraft(firstName: 'Ada'));
      await repo.refreshContact('id-1');
      verifyNever(() => remote.fetchUser(any()));
    });

    test('updates a synced server contact and swallows failures', () async {
      await local.mergeRemoteContacts([remoteUser(3).toEntity()]);
      when(() => remote.fetchUser(3)).thenAnswer(
        (_) async => const ContactDto(id: 3, firstName: 'Fresh', email: 'f@x.io'),
      );
      await repo.refreshContact('r_3');
      expect((await local.getContact('r_3'))!.firstName, 'Fresh');

      when(() => remote.fetchUser(3)).thenThrow(const ServerFailure(500));
      await repo.refreshContact('r_3'); // does not throw
    });
  });
}
