import 'package:flutter/foundation.dart';

/// Menjaga satu jenis gambar (garis horizontal, trendline, ...) supaya daftar yang baru saja
/// dikirim chart tidak dikirim balik ke chart (gema), tanpa menahan daftar yang datang dari
/// Dart sendiri, mis. "Urungkan" setelah "Hapus semua" yang isinya sama dengan kiriman
/// terakhir chart.
class DrawingEchoGuard {
  List<Map<String, dynamic>>? _lastReceived;

  /// Chart melaporkan daftar terbarunya.
  void received(List<Map<String, dynamic>> list) => _lastReceived = list;

  /// Apakah daftar [now] perlu dikirim ke chart. Kalau ya, chart sesudahnya memegang daftar
  /// dari Dart, jadi kiriman chart sebelumnya tidak lagi dianggap gema.
  bool shouldPush(List<dynamic> old, List<dynamic> now) {
    if (listEquals(old, now) || listEquals(now, _lastReceived)) return false;
    _lastReceived = null;
    return true;
  }
}
