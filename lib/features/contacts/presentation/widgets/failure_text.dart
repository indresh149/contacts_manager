import '../../../../core/error/failures.dart';

String describeFailure(AppFailure failure) => switch (failure) {
      NetworkFailure() => "You're offline. Check your connection and try again.",
      TimeoutFailure() => 'The server took too long to respond.',
      ServerFailure() => 'The server is having trouble. Please try again.',
      NotFoundFailure(:final message) => message,
      ClientFailure(:final message) => message,
      UnknownFailure() => 'Something went wrong. Please try again.',
    };
