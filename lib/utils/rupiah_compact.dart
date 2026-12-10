/// Rupiah ringkas untuk nilai besar: 206535361000 -> "Rp 206.5 B".
///
/// Satuan: K (ribu), M (juta), B (miliar), T (triliun), dengan titik sebagai pemisah desimal: sama dengan
/// volume dan Informasi Broker (dan Stockbit), supaya "M" tidak berarti dua hal di app yang sama.
/// [withSign] menambah "+" untuk nilai positif; nilai negatif selalu diawali "-".
/// [decimals] jumlah angka di belakang koma (bawaan 1; Foreign Flow memakai 2: "Rp 224.09 B").
String formatRupiahCompact(num? value, {bool withSign = false, int decimals = 1}) {
  if (value == null) return '-';
  final neg = value < 0;
  final abs = value.abs().toDouble();

  const units = <(double, String)>[
    (1e12, 'T'),
    (1e9, 'B'),
    (1e6, 'M'),
    (1e3, 'K'),
  ];

  String body = 'Rp ${abs.round()}';
  for (var i = 0; i < units.length; i++) {
    final (div, label) = units[i];
    if (abs < div) continue;
    var scaled = abs / div;
    // 999.96 B dibulatkan ke 1 desimal = 1000.0 -> naikkan ke satuan di atasnya (1.0 T)
    if (double.parse(scaled.toStringAsFixed(decimals)) >= 1000 && i > 0) {
      scaled = abs / units[i - 1].$1;
      body = 'Rp ${_dec(scaled, decimals)} ${units[i - 1].$2}';
    } else {
      body = 'Rp ${_dec(scaled, decimals)} $label';
    }
    break;
  }

  final isZero = body == 'Rp 0';
  if (neg && !isZero) return '-$body';
  if (withSign && !isZero) return '+$body';
  return body;
}

/// [decimals] angka di belakang koma. Desimal dibuang hanya kalau semuanya nol: "3.00" -> "3", tapi
/// "230.10" tetap.
String _dec(double v, int decimals) {
  final s = v.toStringAsFixed(decimals);
  final zeros = '.${'0' * decimals}';
  return s.endsWith(zeros) ? s.substring(0, s.length - zeros.length) : s;
}
