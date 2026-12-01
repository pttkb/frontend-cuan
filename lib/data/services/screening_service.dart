import 'package:cuan_app/config/api_paths.dart';
import 'package:cuan_app/data/core/api_client.dart';
import 'package:cuan_app/data/core/auth_interceptor.dart';
import 'package:cuan_app/data/model/screening_models.dart';
import 'package:dio/dio.dart';

/// Screening berita oleh AI. Backend hanya melayani akun superadmin.
class ScreeningService {
  final Dio _dio;
  ScreeningService(AuthInterceptor interceptor)
    : _dio = ApiClient.instance(interceptor);

  Screening _one(Response<dynamic> res) =>
      Screening.fromJson(res.data as Map<String, dynamic>);

  /// Mulai screening di server (memakai kredit AI); pantau dengan [fetch].
  Future<Screening> start(String ticker, {String focus = ''}) async => _one(
    await _dio.post(
      ApiPaths.screening,
      data: {'ticker': ticker, 'focus': focus},
    ),
  );

  Future<Screening> fetch(String id) async =>
      _one(await _dio.get(ApiPaths.screeningDetail(id)));

  /// Hasil terakhir untuk satu emiten, atau null. Tidak memakai kredit.
  Future<Screening?> latest(String ticker) async {
    final res = await _dio.get(
      ApiPaths.screening,
      queryParameters: {'ticker': ticker, 'limit': 1},
    );
    final items = (res.data as Map<String, dynamic>)['items'] as List;
    if (items.isEmpty) return null;
    return Screening.fromJson(items.first as Map<String, dynamic>);
  }

  /// Simpan berita pilihan sebagai berita pendukung.
  Future<Screening> save(String id, List<String> keys) async => _one(
    await _dio.post(ApiPaths.screeningSave(id), data: {'keys': keys}),
  );

  /// Pesan galat dari backend (`detail`), atau pesan umum.
  static String messageOf(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['detail'] is String) {
        return data['detail'] as String;
      }
      if (error.response?.statusCode == 403) {
        return 'Fitur ini khusus superadmin.';
      }
    }
    return 'Gagal menghubungi server. Cek koneksi lalu coba lagi.';
  }
}
