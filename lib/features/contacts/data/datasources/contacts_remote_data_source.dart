import 'package:dio/dio.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/dio_client.dart';
import '../models/contact_dto.dart';

abstract interface class ContactsRemoteDataSource {
  /// Lists users, or searches them when [query] is not empty.
  Future<RemoteUsersPage> fetchUsers({required int skip, required int limit, String query = ''});

  Future<ContactDto> fetchUser(int id);

  /// Returns the server-assigned id.
  Future<int> createUser(ContactDto user);

  Future<void> updateUser(int id, ContactDto user);

  Future<void> deleteUser(int id);
}

class DioContactsRemoteDataSource implements ContactsRemoteDataSource {
  DioContactsRemoteDataSource(this._dio);

  final Dio _dio;

  static const _fields = 'firstName,lastName,email,phone,image,company,address,birthDate';

  @override
  Future<RemoteUsersPage> fetchUsers({required int skip, required int limit, String query = ''}) {
    return _guard(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        query.isEmpty ? '/users' : '/users/search',
        queryParameters: {
          if (query.isNotEmpty) 'q': query,
          'limit': limit,
          'skip': skip,
          'select': _fields,
        },
      );
      return RemoteUsersPage.fromJson(_body(res));
    });
  }

  @override
  Future<ContactDto> fetchUser(int id) => _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>('/users/$id');
        return ContactDto.fromJson(_body(res));
      });

  @override
  Future<int> createUser(ContactDto user) => _guard(() async {
        final res = await _dio.post<Map<String, dynamic>>('/users/add', data: user.toJson());
        final id = ContactDto.fromJson(_body(res)).id;
        if (id == null) throw const UnknownFailure('Server did not return an id');
        return id;
      });

  @override
  Future<void> updateUser(int id, ContactDto user) => _guard(() async {
        await _dio.put<Map<String, dynamic>>('/users/$id', data: user.toJson());
      });

  @override
  Future<void> deleteUser(int id) => _guard(() async {
        await _dio.delete<Map<String, dynamic>>('/users/$id');
      });

  Map<String, dynamic> _body(Response<Map<String, dynamic>> res) {
    final data = res.data;
    if (data == null) throw const UnknownFailure('Empty response');
    return data;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw mapDioException(e);
    } on AppFailure {
      rethrow;
    } on FormatException catch (e) {
      throw UnknownFailure('Malformed response: ${e.message}');
    } on TypeError {
      throw const UnknownFailure('Malformed response');
    }
  }
}
