import 'package:cuan_app/data/core/api_client.dart';
import 'package:cuan_app/data/core/auth_interceptor.dart';
import 'package:dio/dio.dart';

class InfoService {
  final Dio _dio;
  InfoService(AuthInterceptor interceptor)
    : _dio = ApiClient.instance(interceptor);

  /// Syarat & Ketentuan, sudah digabung dengan Kebijakan Privasi oleh backend
  /// (dipisah lagi di `TermsPage`).
  Future<Map<String, dynamic>> getTerms() async {
    final res = await _dio.get('/legal/terms');
    return res.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getFaq() async {
    final res = await _dio.get('/help');
    return res.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getAbout() async {
    final res = await _dio.get('/about');
    return res.data as Map<String, dynamic>;
  }
}
