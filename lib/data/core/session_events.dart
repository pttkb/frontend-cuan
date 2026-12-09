import 'dart:async';

/// Server mencabut sesi login HP ini, jadi user keluar tanpa menekan Keluar.
class SessionEnded {
  const SessionEnded(this.reason);

  /// Isi header `X-Session-Ended` dari backend, mis. `device_limit` (akun
  /// masuk di perangkat ke-4), `reuse` (refresh token lama dipakai lagi).
  /// `null` kalau backend tidak menyebut alasan (sesi kedaluwarsa, password
  /// diganti, keluar dari semua perangkat).
  final String? reason;

  String get title => reason == 'device_limit'
      ? 'Akunmu masuk di perangkat lain'
      : 'Sesi berakhir';

  String get message => reason == 'device_limit'
      ? 'Akunmu baru saja dipakai masuk di perangkat lain, jadi perangkat '
            'ini dikeluarkan otomatis karena batas jumlah perangkat. Masuk '
            'lagi untuk melanjutkan.'
      : 'Kamu sudah dikeluarkan dari akun. Silakan masuk lagi.';
}

/// Saluran satu arah dari lapisan data (TokenRefresher) ke UI
/// (SessionEndedListener), yang menampilkan pesan lalu membuka halaman Masuk.
class SessionEvents {
  SessionEvents._();

  static final _controller = StreamController<SessionEnded>.broadcast();

  static Stream<SessionEnded> get stream => _controller.stream;

  static int _quiet = 0;

  static void emit(SessionEnded event) {
    if (_quiet > 0) return;
    _controller.add(event);
  }

  /// Jalankan [action] (user sendiri sedang keluar) tanpa pesan "sesi
  /// berakhir": request lain yang kebetulan ditolak server di tengah proses
  /// itu bukan tanda dikeluarkan pihak lain.
  static Future<T> quietly<T>(Future<T> Function() action) async {
    _quiet++;
    try {
      return await action();
    } finally {
      _quiet--;
    }
  }
}
