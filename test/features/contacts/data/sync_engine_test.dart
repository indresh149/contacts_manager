import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/data/datasources/contacts_local_data_source.dart';
import 'package:contacts_manager/features/contacts/data/models/outbox_entry.dart';
import 'package:contacts_manager/features/contacts/data/sync/backoff_policy.dart';
import 'package:contacts_manager/features/contacts/data/sync/sync_engine.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/test_helpers.dart';

void main() {
  late Database db;
  late TestClock clock;
  late FakeConnectivity connectivity;
  late MockRemote remote;
  late SqfliteContactsLocalDataSource local;
  late SyncEngine engine;

  const policy = BackoffPolicy(baseDelay: Duration(seconds: 2), maxAttempts: 3);
  const newContact = Contact(id: 'local-1', firstName: 'Ada', email: 'ada@x.io', phone: '+44 1234 5678');

  setUpAll(registerFallbacks);

  setUp(() async {
    db = await openTestDatabase();
    clock = TestClock();
    connectivity = FakeConnectivity();
    remote = MockRemote();
    local = SqfliteContactsLocalDataSource(db, clock: clock.call);
    // Not started: tests drive flush() explicitly for determinism.
    engine = SyncEngine(
      local: local,
      remote: remote,
      connectivity: connectivity,
      clock: clock.call,
      backoff: policy,
    );
  });

  tearDown(() async {
    await engine.dispose();
    await local.close();
    await db.close();
  });

  test('backoff doubles and is capped', () {
    const p = BackoffPolicy(baseDelay: Duration(seconds: 1), maxDelay: Duration(seconds: 5));
    expect([1, 2, 3, 4, 5].map((a) => p.delayAfter(a).inSeconds), [1, 2, 4, 5, 5]);
  });

  test('sends a queued create, stores the server id and marks it synced', () async {
    when(() => remote.createUser(any())).thenAnswer((_) async => 209);
    await local.saveContact(newContact, OutboxOperation.create);

    await engine.flush();

    final c = (await local.getContact('local-1'))!;
    expect(c.remoteId, 209);
    expect(c.syncStatus, SyncStatus.synced);
    expect((await local.syncSummary()).pending, 0);
  });

  test('offline: nothing is sent and work stays pending until connectivity returns', () async {
    connectivity.online = false;
    when(() => remote.createUser(any())).thenAnswer((_) async => 209);
    await local.saveContact(newContact, OutboxOperation.create);
    await engine.start();
    await engine.flush();

    verifyNever(() => remote.createUser(any()));
    expect((await local.getContact('local-1'))!.syncStatus, SyncStatus.pending);

    connectivity.online = true; // start() listens for this.
    await pumpEventQueue();
    await engine.flush();

    verify(() => remote.createUser(any())).called(1);
    expect((await local.getContact('local-1'))!.syncStatus, SyncStatus.synced);
  });

  test('retries transient failures with exponential backoff, then surfaces failure', () async {
    when(() => remote.createUser(any())).thenThrow(const ServerFailure(503));
    await local.saveContact(newContact, OutboxOperation.create);

    await engine.flush(); // attempt 1
    var op = (await db.query('outbox')).single;
    expect(op['attempts'], 1);
    expect(op['next_attempt_at'], clock().add(const Duration(seconds: 2)).millisecondsSinceEpoch);
    expect((await local.getContact('local-1'))!.syncStatus, SyncStatus.pending);

    await engine.flush(); // not due yet: no extra call
    verify(() => remote.createUser(any())).called(1);

    clock.advance(const Duration(seconds: 2));
    await engine.flush(); // attempt 2
    op = (await db.query('outbox')).single;
    expect(op['next_attempt_at'], clock().add(const Duration(seconds: 4)).millisecondsSinceEpoch);

    clock.advance(const Duration(seconds: 4));
    await engine.flush(); // attempt 3 == maxAttempts -> failed

    final c = (await local.getContact('local-1'))!;
    expect(c.syncStatus, SyncStatus.failed);
    expect(c.syncError, 'Server error');
    expect((await local.syncSummary()).failed, 1);

    // User taps "retry": goes back in the queue and succeeds.
    reset(remote);
    when(() => remote.createUser(any())).thenAnswer((_) async => 209);
    await local.retryFailed();
    await engine.flush();
    expect((await local.getContact('local-1'))!.syncStatus, SyncStatus.synced);
  });

  test('non-retryable errors fail immediately', () async {
    await local.mergeRemoteContacts([remoteUser(5).toEntity()]);
    final c = (await local.getContact('r_5'))!;
    await local.saveContact(c.copyWith(firstName: 'X'), OutboxOperation.update);
    when(() => remote.updateUser(5, any())).thenThrow(const ClientFailure(400, 'Bad payload'));

    await engine.flush();

    expect((await local.getContact('r_5'))!.syncStatus, SyncStatus.failed);
    verify(() => remote.updateUser(5, any())).called(1);
  });

  test('connection drop mid-sync releases the operation without counting an attempt', () async {
    when(() => remote.createUser(any())).thenAnswer((_) async {
      connectivity.online = false;
      throw const NetworkFailure();
    });
    await local.saveContact(newContact, OutboxOperation.create);

    await engine.flush();

    final op = (await db.query('outbox')).single;
    expect(op['state'], 'pending');
    expect(op['attempts'], 0);
  });

  test('update of a record the server does not know falls back to create', () async {
    // dummyjson does not persist creates, so PUT /users/209 is a 404.
    await local.saveContact(newContact, OutboxOperation.create);
    await local.completeOperation((await local.dueOperations(clock())).single, remoteId: 209);
    await local.saveContact(newContact.copyWith(firstName: 'Edited'), OutboxOperation.update);
    when(() => remote.updateUser(209, any())).thenThrow(const NotFoundFailure());
    when(() => remote.createUser(any())).thenAnswer((_) async => 210);

    await engine.flush();

    final c = (await local.getContact('local-1'))!;
    expect(c.syncStatus, SyncStatus.synced);
    expect(c.remoteId, 210);
  });

  test('edit then delete offline sends only the delete; 404 on delete counts as done', () async {
    await local.mergeRemoteContacts([remoteUser(9).toEntity()]);
    final c = (await local.getContact('r_9'))!;
    await local.saveContact(c.copyWith(firstName: 'Edited'), OutboxOperation.update);
    await local.deleteContact('r_9');
    when(() => remote.deleteUser(9)).thenThrow(const NotFoundFailure());

    await engine.flush();

    verifyNever(() => remote.updateUser(any(), any()));
    verify(() => remote.deleteUser(9)).called(1);
    expect((await local.syncSummary()).pending, 0);
  });

  test('operations for one contact run in order: create before the queued delete', () async {
    final calls = <String>[];
    when(() => remote.createUser(any())).thenAnswer((_) async {
      calls.add('create');
      // User deletes while the create is on the wire.
      await local.deleteContact('local-1');
      return 209;
    });
    when(() => remote.deleteUser(any())).thenAnswer((inv) async {
      calls.add('delete ${inv.positionalArguments.first}');
    });
    await local.saveContact(newContact, OutboxOperation.create);

    await engine.flush();

    expect(calls, ['create', 'delete 209']);
    expect((await local.syncSummary()).pending, 0);
  });
}
