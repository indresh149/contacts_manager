import 'package:dio/dio.dart';

import '../error/failures.dart';

const _baseUrl = 'https://dummyjson.com';

Dio createDio({String baseUrl = _baseUrl}) {
  return Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 15),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    ),
  );
}

/// Maps a transport-level error into a typed [AppFailure].
AppFailure mapDioException(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const TimeoutFailure();
    case DioExceptionType.connectionError:
      return const NetworkFailure();
    case DioExceptionType.badResponse:
      final code = e.response?.statusCode;
      if (code == 404) return const NotFoundFailure();
      if (code == 429 || (code != null && code >= 500)) {
        return ServerFailure(code);
      }
      return ClientFailure(code, _messageFrom(e.response?.data) ?? 'Request rejected ($code)');
    case DioExceptionType.cancel:
      return const UnknownFailure('Request cancelled');
    case DioExceptionType.badCertificate:
      return const ClientFailure(null, 'Bad certificate');
    case DioExceptionType.unknown:
      // SocketException etc. surface here on some platforms.
      return const NetworkFailure();
  }
}

String? _messageFrom(Object? data) {
  if (data is Map && data['message'] is String) return data['message'] as String;
  return null;
}
