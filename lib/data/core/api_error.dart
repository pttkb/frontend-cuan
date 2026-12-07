import 'package:dio/dio.dart';

/// Ambil pesan yang aman ditampilkan ke user dari balasan error backend.
///
/// FastAPI mengirim `detail` berupa teks (HTTPException) atau list (422 validasi).
/// List 422 memuat `input` yang dikirim user, termasuk password, jadi jangan
/// pernah di-`toString()`: cukup ambil `msg` pertama.
String? apiDetailMessage(DioException e) {
  final data = e.response?.data;
  if (data is! Map) return null;
  final detail = data['detail'];
  if (detail is String && detail.trim().isNotEmpty) return detail.trim();
  if (detail is List && detail.isNotEmpty) {
    final first = detail.first;
    if (first is Map && first['msg'] is String) {
      // Pydantic menambahkan awalan "Value error, " pada pesan dari validator.
      final msg = (first['msg'] as String)
          .replaceFirst(RegExp(r'^Value error,\s*'), '')
          .trim();
      if (msg.isNotEmpty) return msg;
    }
  }
  return null;
}
