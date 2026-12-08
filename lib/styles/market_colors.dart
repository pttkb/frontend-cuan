import 'package:flutter/material.dart';

/// Warna pasar (fondasi F4): naik, turun, datar, dan jenis broker. Satu
/// sumber untuk semua halaman; dulu tiap halaman memakai hijau/merah
/// sendiri (`0xFF21C07A`, `greenAccent`, `red.shade600`, …) yang di mode
/// terang hanya ±2,4:1 di atas putih.
///
/// Semua warna teks di sini kontras ≥4,5:1 terhadap latar halaman dan
/// kartu pada modenya (lihat `market_colors_test.dart`).
@immutable
class MarketColors extends ThemeExtension<MarketColors> {
  const MarketColors({
    required this.up,
    required this.down,
    required this.flat,
    required this.local,
    required this.foreign,
    required this.bumn,
  });

  /// Harga naik / beli / net positif.
  final Color up;

  /// Harga turun / jual / net negatif.
  final Color down;

  /// Tidak berubah (0): netral, tanpa panah.
  final Color flat;

  /// Broker lokal, asing, BUMN (Informasi Broker, Broker Summary).
  final Color local;
  final Color foreign;
  final Color bumn;

  static const light = MarketColors(
    up: Color(0xFF0B7A3E),
    down: Color(0xFFC62828),
    flat: Color(0xFF6B6B6B),
    local: Color(0xFFA16207),
    foreign: Color(0xFFC62828),
    bumn: Color(0xFF0E7490),
  );

  static const dark = MarketColors(
    up: Color(0xFF21C07A),
    down: Color(0xFFFF6B6B),
    flat: Color(0xFFA0A0A0),
    local: Color(0xFFFFC107),
    foreign: Color(0xFFFF7070),
    bumn: Color(0xFF00BCD4),
  );

  static MarketColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MarketColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  /// Warna untuk perubahan [value]: naik, turun, atau datar (0 / kosong).
  Color forChange(num? value) {
    if (value == null || value == 0) return flat;
    return value > 0 ? up : down;
  }

  /// Panah untuk perubahan [value]; null kalau 0 / kosong.
  static IconData? arrowFor(num? value) {
    if (value == null || value == 0) return null;
    return value > 0 ? Icons.arrow_drop_up : Icons.arrow_drop_down;
  }

  @override
  MarketColors copyWith({
    Color? up,
    Color? down,
    Color? flat,
    Color? local,
    Color? foreign,
    Color? bumn,
  }) => MarketColors(
    up: up ?? this.up,
    down: down ?? this.down,
    flat: flat ?? this.flat,
    local: local ?? this.local,
    foreign: foreign ?? this.foreign,
    bumn: bumn ?? this.bumn,
  );

  @override
  MarketColors lerp(MarketColors? other, double t) {
    if (other == null) return this;
    return MarketColors(
      up: Color.lerp(up, other.up, t)!,
      down: Color.lerp(down, other.down, t)!,
      flat: Color.lerp(flat, other.flat, t)!,
      local: Color.lerp(local, other.local, t)!,
      foreign: Color.lerp(foreign, other.foreign, t)!,
      bumn: Color.lerp(bumn, other.bumn, t)!,
    );
  }
}
