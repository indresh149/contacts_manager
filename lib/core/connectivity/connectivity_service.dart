import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Abstraction over platform connectivity so it can be faked in tests.
abstract interface class ConnectivityService {
  Future<bool> get isOnline;

  /// Emits only when the online/offline state actually changes.
  Stream<bool> get onStatusChange;
}

class ConnectivityPlusService implements ConnectivityService {
  ConnectivityPlusService(this._connectivity);

  final Connectivity _connectivity;

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  @override
  Future<bool> get isOnline async =>
      _hasNetwork(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get onStatusChange =>
      _connectivity.onConnectivityChanged.map(_hasNetwork).distinct();
}
