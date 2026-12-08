import 'package:flutter/painting.dart';

/// Gradien merek. Dulu disalin di tiap halaman (Login, Daftar, Lupa
/// Password, OTP, Community, Profil); sekarang satu sumber.
class AppGradients {
  AppGradients._();

  /// Isi tombol utama: teal → teal gelap.
  static const brand = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF00A3A8), Color(0xFF006E72)],
  );

  /// Tepi tombol sekunder: teal → blue grey 900.
  static const brandBorder = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF00A9B8), Color(0xFF263238)],
  );

  /// Isi tombol sekunder, mode terang.
  static const surfaceLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFFFFF), Color(0xFFF3F3F3)],
  );

  /// Isi tombol sekunder, mode gelap.
  static const surfaceDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2B2B2B), Color(0xFF000000)],
  );
}
