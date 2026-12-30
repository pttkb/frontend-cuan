/// Waktu dari backend selalu UTC (lihat database.py di backend). Sebagian endpoint mengirim
/// tanpa penanda zona (mis. "2026-10-14T03:00:00"); kalau di-`DateTime.parse` begitu saja,
/// Dart menganggapnya waktu lokal HP sehingga jam yang tampil bisa geser 7 jam.
DateTime parseServerTime(String value) {
  final hasZone =
      value.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(value);
  return DateTime.parse(hasZone ? value : '${value}Z');
}

/// Ubah ke WIB (UTC+7) untuk ditampilkan, tidak tergantung zona waktu HP.
DateTime toWib(DateTime t) => t.toUtc().add(const Duration(hours: 7));

const _bulanPendek = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String _two(int v) => v.toString().padLeft(2, '0');

/// Jam WIB, mis. "14:35 WIB".
String formatWibClock(DateTime t) {
  final w = toWib(t);
  return '${_two(w.hour)}:${_two(w.minute)} WIB';
}

/// Tanggal dan jam WIB, mis. "16 Okt 2026, 10:30 WIB".
String formatWibDateTime(DateTime t) {
  final w = toWib(t);
  return '${w.day} ${_bulanPendek[w.month - 1]} ${w.year}, '
      '${_two(w.hour)}:${_two(w.minute)} WIB';
}

/// Waktu ringkas untuk daftar terbaru: hari ini "10:30 WIB", "kemarin, 16:05 WIB",
/// selain itu "28 Des 2026, 10:30 WIB". Pergantian harinya menurut WIB.
String formatWibRecent(DateTime t, DateTime now) {
  DateTime day(DateTime x) {
    final w = toWib(x);
    return DateTime.utc(w.year, w.month, w.day);
  }

  return switch (day(now).difference(day(t)).inDays) {
    0 => formatWibClock(t),
    1 => 'kemarin, ${formatWibClock(t)}',
    _ => formatWibDateTime(t),
  };
}

const _hariPendek = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

/// Tanggal kalender (komponen y/m/d dipakai apa adanya) -> "Jum, 5 Des".
String formatHariTanggal(DateTime date) =>
    '${_hariPendek[date.weekday - 1]}, ${date.day} ${_bulanPendek[date.month - 1]}';
