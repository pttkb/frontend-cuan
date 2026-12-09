import 'package:cuan_app/data/core/api_client.dart';
import 'package:cuan_app/data/core/auth_interceptor.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/response/me_response.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class UsersService {
  final Dio _dio;
  UsersService._(this._dio);

  /// Khusus test: pakai Dio sendiri (server tiruan).
  @visibleForTesting
  UsersService.withDio(this._dio);

  factory UsersService.fromStorage(TokenStorage storage) {
    final interceptor = AuthInterceptor.withRefresh(storage);
    final dio = ApiClient.instance(interceptor);
    return UsersService._(dio);
  }

  Future<MeResponse> me() async {
    final res = await _dio.get('/users/me');
    return MeResponse.fromJson(res.data as Map<String, dynamic>);
  }

  /// Kirim hanya field yang tidak null. String kosong mengosongkan field
  /// (mis. domisili dihapus). `username` belum diterima backend (diabaikan).
  Future<void> updateMe({
    String? name,
    String? username,
    String? birthPlace,
    String? birthDate, // YYYY-MM-DD
    String? domicile,
    String? phone,
  }) async {
    await _dio.put(
      '/users/me',
      data: {
        if (name != null) 'name': name,
        if (username != null) 'username': username,
        if (birthPlace != null) 'birth_place': birthPlace,
        if (birthDate != null) 'birth_date': birthDate,
        if (domicile != null) 'domicile': domicile,
        if (phone != null) 'phone': phone,
      },
    );
  }
}
