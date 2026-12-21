import 'package:equatable/equatable.dart';

enum OutboxOperation { create, update, delete }

enum OutboxState { pending, inFlight, failed }

/// One queued mutation waiting to be sent to the server.
///
/// It stores only *which* contact and *what kind* of change; the payload is
/// read from the contact row at send time, so the latest local edit always
/// wins and repeated edits never pile up.
class OutboxEntry extends Equatable {
  const OutboxEntry({
    required this.id,
    required this.contactId,
    required this.operation,
    required this.state,
    required this.attempts,
    required this.nextAttemptAt,
    this.lastError,
  });

  final int id;
  final String contactId;
  final OutboxOperation operation;
  final OutboxState state;
  final int attempts;
  final DateTime nextAttemptAt;
  final String? lastError;

  @override
  List<Object?> get props => [id, contactId, operation, state, attempts, nextAttemptAt, lastError];
}
