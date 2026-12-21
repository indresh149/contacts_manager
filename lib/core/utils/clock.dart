/// Injectable time source so time-dependent logic (backoff) is testable.
typedef Clock = DateTime Function();
