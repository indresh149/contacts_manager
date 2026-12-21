import 'dart:math' as math;

/// Exponential backoff: base, 2×base, 4×base … capped at [maxDelay].
class BackoffPolicy {
  const BackoffPolicy({
    this.baseDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(minutes: 1),
    this.maxAttempts = 5,
  });

  final Duration baseDelay;
  final Duration maxDelay;

  /// After this many failed attempts an operation is marked failed and
  /// surfaced to the user instead of retried automatically.
  final int maxAttempts;

  /// Delay before attempt number [attempt] + 1, where [attempt] >= 1.
  Duration delayAfter(int attempt) {
    final factor = math.pow(2, math.max(0, attempt - 1)).toInt();
    final ms = baseDelay.inMilliseconds * factor;
    return Duration(milliseconds: math.min(ms, maxDelay.inMilliseconds));
  }
}
