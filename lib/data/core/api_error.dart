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

/// Pesan bawaan FastAPI/Starlette berbahasa Inggris yang tidak berguna untuk
/// user; kalau `detail` berisi salah satunya, pakai pesan per status.
const _genericDetails = {
  'not authenticated',
  'unauthorized',
  'forbidden',
  'not found',
  'method not allowed',
  'internal server error',
  'too many requests',
  'could not validate credentials',
};

/// Satu-satunya cara mengubah error menjadi kalimat untuk user (fondasi F1).
///
/// - Jaringan: offline, timeout, sertifikat → kalimat biasa.
/// - 4xx: `detail` dari backend (sudah berbahasa Indonesia), kecuali pesan
///   bawaan berbahasa Inggris; selain itu kalimat per status (401, 403, 404,
///   409, 422, 429 dengan Retry-After).
/// - 5xx: kalimat umum. `detail` 5xx bisa berisi exception Python mentah
///   (mis. "Gagal menghubungi gateway: …"), jadi tidak ditampilkan.
/// - `Exception('…')` dari service kita sendiri: isinya (tanpa awalan
///   "Exception: ").
/// - Selain itu [fallback]. Jangan pernah tampilkan `error.toString()`.
String friendlyError(
  Object? error, {
  String fallback = 'Terjadi kesalahan. Coba lagi.',
}) {
  if (error is DioException) return _dioMessage(error, fallback);
  if (error is Exception) {
    // Hanya `Exception('…')` biasa yang toString-nya diawali "Exception: ";
    // FormatException dkk. (pesan teknis) diawali nama tipenya sendiri.
    final text = error.toString();
    if (text.startsWith('Exception: ')) {
      final msg = text.substring('Exception: '.length).trim();
      if (msg.isNotEmpty) return msg;
    }
  }
  return fallback;
}

String _dioMessage(DioException e, String fallback) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return 'Server terlalu lama merespons. Coba lagi.';
    case DioExceptionType.connectionError:
      return 'Tidak bisa terhubung ke server. Periksa koneksi internet kamu.';
    case DioExceptionType.badCertificate:
      return 'Koneksi ke server tidak aman. Coba lagi nanti.';
    case DioExceptionType.cancel:
      return fallback;
    case DioExceptionType.badResponse:
    case DioExceptionType.unknown:
      break;
  }

  final status = e.response?.statusCode;
  if (status == null) {
    // unknown tanpa respons: biasanya koneksi terputus di tengah jalan.
    return e.type == DioExceptionType.unknown
        ? 'Tidak bisa terhubung ke server. Periksa koneksi internet kamu.'
        : fallback;
  }
  if (status >= 500) {
    return 'Server sedang bermasalah. Coba lagi beberapa saat lagi.';
  }

  final detail = apiDetailMessage(e);
  if (detail != null && !_genericDetails.contains(detail.toLowerCase())) {
    return detail;
  }
  switch (status) {
    case 401:
      return 'Sesi kamu sudah berakhir. Silakan masuk lagi.';
    case 403:
      return 'Kamu tidak punya akses ke fitur ini.';
    case 404:
      return 'Data tidak ditemukan.';
    case 409:
      return 'Data ini sudah ada.';
    case 422:
      return 'Data yang dikirim belum sesuai. Periksa lagi isiannya.';
    case 429:
      final wait = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return wait != null && wait > 0
          ? 'Terlalu banyak percobaan. Coba lagi dalam $wait detik.'
          : 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.';
  }
  return fallback;
}
