import 'package:equatable/equatable.dart';

/// Counts of outbox operations still waiting to reach the server.
class SyncSummary extends Equatable {
  const SyncSummary({this.pending = 0, this.failed = 0});

  final int pending;
  final int failed;

  bool get isIdle => pending == 0 && failed == 0;

  @override
  List<Object?> get props => [pending, failed];
}
