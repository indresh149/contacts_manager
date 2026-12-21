/// Typed failures surfaced by the data layer.
///
/// Every exception that crosses a layer boundary is one of these, so callers
/// can `switch` exhaustively instead of inspecting raw Dio/SQL errors.
sealed class AppFailure implements Exception {
  const AppFailure(this.message);

  final String message;

  /// Whether retrying the same request later could succeed.
  bool get isRetryable;

  @override
  String toString() => '$runtimeType: $message';
}

/// No connection, DNS failure, socket closed mid-request.
final class NetworkFailure extends AppFailure {
  const NetworkFailure([super.message = 'No internet connection']);

  @override
  bool get isRetryable => true;
}

final class TimeoutFailure extends AppFailure {
  const TimeoutFailure([super.message = 'The request timed out']);

  @override
  bool get isRetryable => true;
}

/// 5xx and 429 responses.
final class ServerFailure extends AppFailure {
  const ServerFailure(this.statusCode, [super.message = 'Server error']);

  final int? statusCode;

  @override
  bool get isRetryable => true;
}

final class NotFoundFailure extends AppFailure {
  const NotFoundFailure([super.message = 'Resource not found']);

  @override
  bool get isRetryable => false;
}

/// 4xx other than 404/429: the request itself is wrong, retrying won't help.
final class ClientFailure extends AppFailure {
  const ClientFailure(this.statusCode, super.message);

  final int? statusCode;

  @override
  bool get isRetryable => false;
}

/// Unparseable payloads and anything unexpected.
final class UnknownFailure extends AppFailure {
  const UnknownFailure([super.message = 'Something went wrong']);

  @override
  bool get isRetryable => false;
}
