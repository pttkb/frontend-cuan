const _bulan = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// Tanggal lengkap berbahasa Indonesia, mis. "21 Mei 1990".
String formatTanggal(DateTime d) => '${d.day} ${_bulan[d.month - 1]} ${d.year}';

/// "1990-05-21" (format backend) -> "21 Mei 1990"; null kalau kosong / tidak valid.
String? formatTanggalIso(String? iso) {
  final d = DateTime.tryParse(iso ?? '');
  return d == null ? null : formatTanggal(d);
}

/// Tanggal untuk backend: "YYYY-MM-DD".
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
