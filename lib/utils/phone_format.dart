String toE164ID(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (raw.trim().startsWith('+')) return '+$digits';
  if (digits.startsWith('62')) return '+$digits';
  if (digits.startsWith('0')) return '+62${digits.substring(1)}';
  return '+62$digits';
}

/// Nomor HP untuk ditampilkan: "+6281234567890" -> "0812-3456-7890".
String formatPhoneID(String? raw) {
  final s = (raw ?? '').trim();
  if (s.isEmpty) return '';
  final e164 = toE164ID(s);
  if (!e164.startsWith('+62')) return s;
  final local = '0${e164.substring(3)}';
  final parts = <String>[];
  for (var i = 0; i < local.length; i += 4) {
    parts.add(local.substring(i, i + 4 > local.length ? local.length : i + 4));
  }
  return parts.join('-');
}
