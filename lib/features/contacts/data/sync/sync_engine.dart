import 'dart:async';

import '../../../../core/connectivity/connectivity_service.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/utils/clock.dart';
import '../datasources/contacts_local_data_source.dart';
import '../datasources/contacts_remote_data_source.dart';
import '../models/contact_dto.dart';
import '../models/outbox_entry.dart';
import 'backoff_policy.dart';

enum _Outcome { done, offline }

/// Drains the outbox to the server.
///
/// * Runs on start, whenever the user queues work, when connectivity comes
///   back, and when the next backoff timer fires.
/// * Only one drain runs at a time; triggers during a drain cause one more pass.
/// * Per contact, operations are strictly ordered (head-of-line only).
class SyncEngine {
  SyncEngine({
    required this._local,
    required this._remote,
    required this._connectivity,
    this._clock = DateTime.now,
    this.backoff = const BackoffPolicy(),
  });

  final ContactsLocalDataSource _local;
  final ContactsRemoteDataSource _remote;
  final ConnectivityService _connectivity;
  final Clock _clock;
  final BackoffPolicy backoff;

  final _subs = <StreamSubscription<Object?>>[];
  Timer? _timer;
  Future<void>? _inProgress;
  bool _rerun = false;
  bool _disposed = false;

  Future<void> start() async {
    await _local.resetInFlight();
    _subs
      ..add(_connectivity.onStatusChange.where((online) => online).listen((_) => flush()))
      ..add(_local.outboxChanges.listen((_) => flush()));
    unawaited(flush());
  }

  /// Completes when the current drain (including any re-run) has finished.
  Future<void> flush() {
    if (_disposed) return Future.value();
    final running = _inProgress;
    if (running != null) {
      _rerun = true;
      return running;
    }
    final run = _run().whenComplete(() => _inProgress = null);
    _inProgress = run;
    return run;
  }

  Future<void> _run() async {
    _timer?.cancel();
    var online = true;
    do {
      _rerun = false;
      online = await _drain();
    } while (_rerun && !_disposed);
    // Offline: wait for the connectivity event instead of polling.
    if (online) await _scheduleNextAttempt();
  }

  /// Returns false when it stopped because the device is offline.
  Future<bool> _drain() async {
    while (!_disposed) {
      if (!await _connectivity.isOnline) return false;
      final due = await _local.dueOperations(_clock());
      if (due.isEmpty) return true;
      for (final op in due) {
        if (_disposed) return true;
        if (await _process(op) == _Outcome.offline) return false;
      }
    }
    return true;
  }

  Future<_Outcome> _process(OutboxEntry op) async {
    await _local.markInFlight(op);
    try {
      final remoteId = await _send(op);
      await _local.completeOperation(op, remoteId: remoteId);
      return _Outcome.done;
    } on AppFailure catch (failure) {
      if (failure is NetworkFailure && !await _connectivity.isOnline) {
        // Connection dropped mid-sync: not the operation's fault.
        await _local.releaseOperation(op);
        return _Outcome.offline;
      }
      await _recordFailure(op, failure);
      return _Outcome.done;
    } catch (e) {
      await _recordFailure(op, UnknownFailure(e.toString()));
      return _Outcome.done;
    }
  }

  Future<void> _recordFailure(OutboxEntry op, AppFailure failure) async {
    final attempts = op.attempts + 1;
    if (failure.isRetryable && attempts < backoff.maxAttempts) {
      await _local.rescheduleOperation(
        op,
        attempts: attempts,
        nextAttemptAt: _clock().add(backoff.delayAfter(attempts)),
        error: failure.message,
      );
    } else {
      await _local.failOperation(op, attempts: attempts, error: failure.message);
    }
  }

  /// Sends [op]; returns a server id when one was assigned.
  Future<int?> _send(OutboxEntry op) async {
    final contact = await _local.getContact(op.contactId, includeDeleted: true);
    if (contact == null) return null; // Removed locally before it was sent.
    final dto = ContactDto.fromEntity(contact);
    final remoteId = contact.remoteId;

    switch (op.operation) {
      case OutboxOperation.create:
        return _remote.createUser(dto);
      case OutboxOperation.update:
        if (remoteId == null) return _remote.createUser(dto);
        try {
          await _remote.updateUser(remoteId, dto);
          return null;
        } on NotFoundFailure {
          // Gone on the server (or never persisted, as with dummyjson):
          // the local copy is authoritative, so re-create it.
          return _remote.createUser(dto);
        }
      case OutboxOperation.delete:
        if (remoteId == null) return null;
        try {
          await _remote.deleteUser(remoteId);
        } on NotFoundFailure {
          // Already gone: deleting is idempotent.
        }
        return null;
    }
  }

  Future<void> _scheduleNextAttempt() async {
    if (_disposed) return;
    final next = await _local.nextAttemptAt();
    if (next == null || _disposed) return;
    var delay = next.difference(_clock());
    if (delay.isNegative) delay = Duration.zero;
    _timer?.cancel();
    _timer = Timer(delay, flush);
  }

  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }
}
