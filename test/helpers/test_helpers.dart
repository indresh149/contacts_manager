import 'dart:async';

import 'package:contacts_manager/core/connectivity/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/data/datasources/app_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/contacts_remote_data_source.dart';
import 'package:contacts_manager/features/contacts/data/models/contact_dto.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockRemote extends Mock implements ContactsRemoteDataSource {}

/// Connectivity whose state the test flips by hand.
class FakeConnectivity implements ConnectivityService {
  FakeConnectivity({this._online = true});

  bool _online;
  final _controller = StreamController<bool>.broadcast();

  set online(bool value) {
    if (value == _online) return;
    _online = value;
    _controller.add(value);
  }

  @override
  Future<bool> get isOnline async => _online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;
}

/// Manually advanced clock.
class TestClock {
  TestClock([DateTime? start]) : now = start ?? DateTime(2026, 1, 1, 12);

  DateTime now;

  DateTime call() => now;

  void advance(Duration d) => now = now.add(d);
}

/// Fresh, isolated in-memory database per call.
Future<Database> openTestDatabase() {
  sqfliteFfiInit();
  return openAppDatabase(
    factory: databaseFactoryFfi,
    path: inMemoryDatabasePath,
    singleInstance: false,
  );
}

ContactDto remoteUser(int id, {String first = 'User', String last = 'Remote'}) => ContactDto(
      id: id,
      firstName: '$first$id',
      lastName: last,
      email: 'user$id@example.com',
      phone: '+1 555 000 ${id.toString().padLeft(4, '0')}',
    );

void registerFallbacks() {
  registerFallbackValue(const ContactDto());
}
