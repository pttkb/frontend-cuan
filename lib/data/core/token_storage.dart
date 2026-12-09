import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
    : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;
  static const _kAccess = 'access_token';
  static const _kRefresh = 'refresh_token';
  static const _kDeviceId = 'device_id';

  Future<void> saveTokens({
    required String access,
    required String refresh,
  }) async {
    await _s.write(key: _kAccess, value: access);
    await _s.write(key: _kRefresh, value: refresh);
  }

  Future<String?> getAccess() => _s.read(key: _kAccess);
  Future<String?> getRefresh() => _s.read(key: _kRefresh);

  /// Hapus token (keluar). ID device sengaja tidak ikut dihapus.
  Future<void> clear() async {
    await _s.delete(key: _kAccess);
    await _s.delete(key: _kRefresh);
  }

  /// ID acak perangkat ini (32 karakter hex), dibuat sekali saat pertama
  /// dibutuhkan dan tetap sama walau keluar-masuk akun. Dikirim saat login
  /// supaya server bisa membatasi jumlah perangkat per akun dan mengenali HP
  /// yang sama login lagi. Bukan data pribadi: tidak diturunkan dari IMEI,
  /// nomor seri, atau akun Google. Null hanya kalau ID baru pun tidak bisa
  /// disimpan (tanpa ID, login dihitung perangkat app versi lama).
  Future<String?> deviceId() async {
    String? saved;
    try {
      saved = await _s.read(key: _kDeviceId);
    } catch (_) {
      // Nilai lama tidak bisa dibaca lagi (mis. HP dipulihkan dari cadangan
      // dan kunci keystore berganti): buang, lalu buat ID baru di bawah.
      try {
        await _s.delete(key: _kDeviceId);
      } catch (_) {}
    }
    if (saved != null && saved.length >= 16) return saved;
    final rnd = Random.secure();
    final id = List.generate(
      16,
      (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    try {
      await _s.write(key: _kDeviceId, value: id);
      return id;
    } catch (_) {
      return null;
    }
  }
}
