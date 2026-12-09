import 'dart:convert';

/// Waktu kedaluwarsa (`exp`) access token JWT, atau null kalau token bukan
/// JWT / tidak punya `exp`. Hanya membaca isi token, tidak memverifikasi
/// tanda tangan (itu tugas backend).
DateTime? jwtExpiry(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    final exp = payload is Map ? payload['exp'] : null;
    if (exp is! num) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      (exp * 1000).round(),
      isUtc: true,
    );
  } catch (_) {
    return null;
  }
}

/// true kalau token sudah atau hampir (dalam [margin]) kedaluwarsa.
bool jwtExpiresSoon(
  String token, {
  DateTime? now,
  Duration margin = const Duration(seconds: 30),
}) {
  final exp = jwtExpiry(token);
  if (exp == null) return false;
  return !exp.isAfter((now ?? DateTime.now().toUtc()).add(margin));
}
