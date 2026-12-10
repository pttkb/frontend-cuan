import 'dart:async';

import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/model/checkout_response.dart';
import 'package:cuan_app/data/model/qris_query_response.dart';
import 'package:cuan_app/data/services/checkout_service.dart';
import 'package:cuan_app/data/services/qris_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

/// Status QR yang sedang ditampilkan.
enum QrisStatus {
  /// Menunggu dibayar; dicek otomatis tiap 5 detik.
  pending,

  /// Gateway belum bisa dihubungi; status sebenarnya belum diketahui.
  unknown,
  paid,
  expired,
}

/// Hasil tombol "Saya sudah bayar".
enum QrisCheckResult {
  paid,
  pending,
  expired,

  /// Gagal mengecek (koneksi / gateway).
  failed,
}

class QrisProvider extends ChangeNotifier {
  final CheckoutService _checkout;
  final QrisService _qris;

  QrisProvider(this._checkout, this._qris);

  bool loading = false;
  String? error;

  /// Checkout membership ditolak (409) karena user sudah member seumur hidup; pesannya di [error].
  /// Mencoba lagi tidak ada gunanya.
  bool alreadyMember = false;

  CheckoutResponse? current;
  QrisStatus status = QrisStatus.pending;

  /// "Saya sudah bayar" sedang mengecek.
  bool checking = false;

  bool get paid => status == QrisStatus.paid;
  bool get expired => status == QrisStatus.expired;

  /// Teks untuk user; tidak pernah berisi pesan teknis dari backend.
  String get statusText => switch (status) {
    QrisStatus.paid => 'Pembayaran berhasil',
    QrisStatus.expired => 'QR kedaluwarsa',
    QrisStatus.unknown => 'Status belum bisa dicek, kami coba lagi otomatis',
    QrisStatus.pending => 'Menunggu pembayaran',
  };

  Timer? _pollTimer;

  /// Pengecekan yang sedang berjalan. Polling dan tombol "Saya sudah bayar"
  /// memakai yang sama: tanpa ini, kalau gateway lambat (> interval polling),
  /// request /qris/query menumpuk dan backend memproses pembayaran yang sama
  /// berkali-kali.
  Future<QrisQueryResponse?>? _inflight;

  // Barang checkout terakhir, untuk "Buat QR baru".
  String? _packageCode;
  String? _journalId;

  /// Isi [packageCode] untuk beli membership, atau [journalId] untuk unlock satu journal premium.
  Future<void> startCheckout({
    String? packageCode,
    String? journalId,
    int validTime = 9000,
    bool reuseIfPending = true,
  }) async {
    // Bersihkan sisa checkout sebelumnya: kalau checkout ini gagal, halaman detail
    // jangan sampai nampilin QR / invoice lama.
    await stopPolling();
    _inflight = null;
    _packageCode = packageCode;
    _journalId = journalId;
    current = null;
    loading = true;
    checking = false;
    error = null;
    alreadyMember = false;
    status = QrisStatus.pending;
    notifyListeners();

    try {
      current = await _checkout.checkout(
        packageCode: packageCode,
        journalId: journalId,
        validTime: validTime,
        reuseIfPending: reuseIfPending,
      );
      debugPrint(
        'CHECKOUT: invoice=${current?.invoiceId} ref=${current?.partnerRefNo}',
      );
      loading = false;
      notifyListeners();

      _startPolling();
    } catch (e) {
      loading = false;
      alreadyMember =
          packageCode != null &&
          e is DioException &&
          e.response?.statusCode == 409;
      error = friendlyError(
        e,
        fallback: 'Gagal memulai checkout. Silakan coba lagi.',
      );
      notifyListeners();
    }
  }

  /// QR kedaluwarsa: buat QR baru untuk barang yang sama, tanpa kembali ke
  /// halaman persetujuan. Backend membuat invoice baru kalau yang lama habis.
  Future<void> renew() =>
      startCheckout(packageCode: _packageCode, journalId: _journalId);

  void _startPolling() {
    _pollTimer?.cancel();
    final ref = current?.partnerRefNo;
    if (ref == null || ref.isEmpty) return;

    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_inflight != null) return; // pengecekan sebelumnya belum selesai
      _check();
    });
  }

  /// Satu pengecekan; kalau sudah ada yang berjalan, ikut menunggu hasilnya.
  /// null = gagal (koneksi) atau hasilnya milik checkout lama.
  Future<QrisQueryResponse?> _check() {
    final running = _inflight;
    if (running != null) return running;
    final ref = current?.partnerRefNo;
    if (ref == null || ref.isEmpty) return Future.value();

    final f = () async {
      try {
        final r = await _qris.query(partnerRefNo: ref);
        // Checkout lain sudah dimulai selagi menunggu: abaikan hasil yang basi ini
        if (current?.partnerRefNo != ref) return null;
        _apply(r);
        return r;
      } catch (_) {
        return null;
      }
    }();
    _inflight = f;
    f.whenComplete(() {
      if (identical(_inflight, f)) _inflight = null;
    });
    return f;
  }

  void _apply(QrisQueryResponse r) {
    if (r.isPaid) {
      status = QrisStatus.paid;
      stopPolling();
    } else if (r.isExpired) {
      status = QrisStatus.expired;
      stopPolling();
    } else {
      status = r.isUnknown ? QrisStatus.unknown : QrisStatus.pending;
    }
    notifyListeners();
  }

  /// Tombol "Saya sudah bayar" dan saat app aktif lagi: cek sekarang.
  Future<QrisCheckResult> refreshOnce() async {
    if (paid) return QrisCheckResult.paid;
    if (expired) return QrisCheckResult.expired;
    checking = true;
    notifyListeners();
    final r = await _check();
    checking = false;
    notifyListeners();
    if (r == null || r.isUnknown) return QrisCheckResult.failed;
    if (r.isPaid) return QrisCheckResult.paid;
    if (r.isExpired) return QrisCheckResult.expired;
    return QrisCheckResult.pending;
  }

  /// Hitung mundur habis: cek terakhir kali (siapa tahu baru saja dibayar),
  /// kalau belum terbayar QR dianggap kedaluwarsa dan polling berhenti.
  Future<void> expireIfUnpaid() async {
    final ref = current?.partnerRefNo;
    if (paid || expired || ref == null) return;
    final r = await _check();
    // Sudah terbayar / sudah ditandai, atau checkout lain dimulai selagi menunggu.
    if (paid || r?.isExpired == true || current?.partnerRefNo != ref) return;
    status = QrisStatus.expired;
    await stopPolling();
    notifyListeners();
  }

  /// Lupakan checkout terakhir (dipanggil saat logout) supaya akun berikutnya
  /// tidak melihat QR atau status milik akun sebelumnya.
  void reset() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _inflight = null;
    _packageCode = _journalId = null;
    current = null;
    loading = false;
    checking = false;
    error = null;
    alreadyMember = false;
    status = QrisStatus.pending;
    notifyListeners();
  }

  Future<void> stopPolling() async {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}
