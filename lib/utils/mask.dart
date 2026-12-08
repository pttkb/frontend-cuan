/// Email disamarkan untuk ditampilkan, mis. "albert@gmail.com" -> "al***@gmail.com".
String maskEmail(String? email) {
  final e = (email ?? '').trim();
  final at = e.indexOf('@');
  if (at < 1) return e.isEmpty ? '—' : e;
  final name = e.substring(0, at);
  final shown = name.length <= 2 ? name[0] : name.substring(0, 2);
  return '$shown***${e.substring(at)}';
}

/// Nomor HP disamarkan, mis. "+6281234567890" -> "+62****890".
String maskPhone(String? phone) {
  final d = (phone ?? '').replaceAll(RegExp(r'\s+'), '');
  if (d.isEmpty) return '—';
  if (d.length <= 6) return '${d.substring(0, 2)}***';
  return '${d.substring(0, 3)}****${d.substring(d.length - 3)}';
}
