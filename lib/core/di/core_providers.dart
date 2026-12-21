import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../connectivity/connectivity_service.dart';
import '../network/dio_client.dart';
import '../utils/clock.dart';

/// Opened in `main` before `runApp` and injected via an override.
final databaseProvider = Provider<Database>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

final clockProvider = Provider<Clock>((ref) => DateTime.now);

final dioProvider = Provider<Dio>((ref) {
  final dio = createDio();
  ref.onDispose(dio.close);
  return dio;
});

final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityPlusService(Connectivity()),
);

final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = ref.watch(connectivityServiceProvider);
  yield await connectivity.isOnline;
  yield* connectivity.onStatusChange;
});
