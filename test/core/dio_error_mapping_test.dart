import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/core/network/dio_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final req = RequestOptions(path: '/users');

  DioException bad(int code, [Object? data]) => DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: req, statusCode: code, data: data),
  );

  test('maps transport errors to typed, retry-aware failures', () {
    expect(
      mapDioException(DioException(requestOptions: req, type: DioExceptionType.connectionTimeout)),
      isA<TimeoutFailure>(),
    );
    expect(
      mapDioException(DioException(requestOptions: req, type: DioExceptionType.connectionError)),
      isA<NetworkFailure>(),
    );
    expect(mapDioException(bad(404)), isA<NotFoundFailure>());
    expect(mapDioException(bad(503)), isA<ServerFailure>().having((f) => f.isRetryable, 'retryable', true));
    expect(mapDioException(bad(429)), isA<ServerFailure>());
    final client = mapDioException(bad(400, {'message': 'Invalid email'}));
    expect(client, isA<ClientFailure>().having((f) => f.message, 'message', 'Invalid email'));
    expect(client.isRetryable, isFalse);
  });
}
