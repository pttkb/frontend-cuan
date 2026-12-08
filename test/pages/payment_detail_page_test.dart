import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/checkout_response.dart';
import 'package:cuan_app/data/model/payment_method.dart';
import 'package:cuan_app/data/model/qris_query_response.dart';
import 'package:cuan_app/data/services/checkout_service.dart';
import 'package:cuan_app/data/services/qris_service.dart';
import 'package:cuan_app/pages/payments/payment_detail_page.dart';
import 'package:cuan_app/pages/payments/payment_launcher_page.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:cuan_app/utils/qr_export.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeCheckout implements CheckoutService {
  _FakeCheckout({this.expiresIn = const Duration(minutes: 10)});
  Duration? expiresIn;
  int n = 0;

  /// Lempar galat pada pemanggilan pertama (gateway timeout).
  bool failFirst = false;

  @override
  Future<CheckoutResponse> checkout({
    String? packageCode,
    String? journalId,
    int validTime = 9000,
    bool reuseIfPending = true,
  }) async {
    n++;
    if (failFirst && n == 1) {
      throw Exception('Gateway QRIS sedang sibuk. Coba lagi sebentar.');
    }
    final exp = expiresIn;
    return CheckoutResponse(
      ok: true,
      reusedInvoice: false,
      invoiceId: 'inv$n',
      invoiceNumber: 'INV-$n',
      amount: '501.00',
      paymentId: 'pay$n',
      partnerRefNo: 'ref$n',
      qrContent: 'qr-content-$n',
      expiresAt: exp == null ? null : DateTime.now().add(exp),
    );
  }
}

class _FakeQris implements QrisService {
  QrisQueryResponse Function() reply = () => QrisQueryResponse(
    ok: true,
    partnerRefNo: 'x',
    latestStatus: '03',
    isPaid: false,
    status: 'pending',
    message: 'Menunggu pembayaran',
  );
  int calls = 0;

  @override
  Future<QrisQueryResponse> query({required String partnerRefNo}) async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return reply();
  }
}

QrisQueryResponse _paid() => QrisQueryResponse(
  ok: true,
  partnerRefNo: 'x',
  latestStatus: '00',
  isPaid: true,
  status: 'paid',
  message: 'Pembayaran sukses',
);

const _qris = PaymentMethod(
  id: 'qris',
  label: 'QRIS',
  logoAsset: 'assets/payments/qris.png',
  group: PaymentGroup.qris,
);

Future<void> _frames(WidgetTester t, int ms) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

void _tall(WidgetTester t) {
  t.view.physicalSize = const Size(420, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Widget _app(QrisProvider q, Widget home) =>
    ChangeNotifierProvider<QrisProvider>.value(
      value: q,
      child: MaterialApp(
        theme: AppTheme.light,
        routes: {AppRoutes.help: (_) => const Scaffold()},
        home: home,
      ),
    );

/// Siapkan QR (seperti launcher), lalu buka halaman QRIS.
Future<QrisProvider> _open(
  WidgetTester t, {
  _FakeCheckout? checkout,
  _FakeQris? qris,
}) async {
  _tall(t);
  final q = QrisProvider(checkout ?? _FakeCheckout(), qris ?? _FakeQris());
  await q.startCheckout(packageCode: 'LIFETIME');
  await t.pumpWidget(
    _app(
      q,
      const PaymentDetailPage(
        method: _qris,
        invoiceId: 'inv1',
        amount: 501,
        planTitle: 'Membership',
      ),
    ),
  );
  await _frames(t, 600);
  return q;
}

Future<void> _close(WidgetTester t, QrisProvider q) async {
  await t.pumpWidget(const SizedBox());
  q.dispose();
}

AppButton _payButton(WidgetTester t) => t.widget<AppButton>(
  find.ancestor(
    of: find.text('Saya sudah bayar'),
    matching: find.byType(AppButton),
  ),
);

void main() {
  testWidgets('menampilkan yang dibayar, nomor invoice, batas bayar WIB', (
    t,
  ) async {
    final q = await _open(t);
    expect(find.text('Membership'), findsOneWidget);
    expect(find.text('INV-1'), findsOneWidget);
    expect(find.text('Rp 501'), findsOneWidget);
    expect(find.textContaining('Bayar sebelum'), findsOneWidget);
    expect(find.textContaining('WIB'), findsOneWidget);
    expect(find.text('Menunggu pembayaran · dicek otomatis'), findsOneWidget);
    expect(find.text('Cara bayar'), findsOneWidget);
    expect(find.text('Panduan Penyetoran'), findsNothing);
    await _close(t, q);
  });

  testWidgets('tanpa batas bayar dari backend: hitung mundur disembunyikan', (
    t,
  ) async {
    final q = await _open(t, checkout: _FakeCheckout(expiresIn: null));
    expect(find.textContaining('Bayar sebelum'), findsNothing);
    expect(find.textContaining('20:'), findsNothing); // dulu palsu 20:20
    await _close(t, q);
  });

  testWidgets('"Saya sudah bayar" belum terdeteksi: loading lalu pesan', (
    t,
  ) async {
    final q = await _open(t);
    await t.tap(find.text('Saya sudah bayar'));
    await t.pump();
    expect(find.text('Mengecek pembayaran…'), findsOneWidget);
    await _frames(t, 200);
    expect(
      find.text('Pembayaran belum terdeteksi. Kami cek otomatis tiap 5 detik.'),
      findsOneWidget,
    );
    await _close(t, q);
  });

  testWidgets('gateway galat: pesan teknis tidak tampil', (t) async {
    final qris = _FakeQris()
      ..reply = () => QrisQueryResponse(
        ok: true,
        partnerRefNo: 'x',
        latestStatus: null,
        isPaid: false,
        status: 'pending',
        message: 'Gagal menghubungi gateway: ConnectTimeout(host=…)',
      );
    final q = await _open(t, qris: qris);
    await t.tap(find.text('Saya sudah bayar'));
    await _frames(t, 300);
    expect(find.textContaining('gateway'), findsNothing);
    expect(
      find.text('Status belum bisa dicek, kami coba lagi otomatis'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Status belum bisa dicek. Periksa koneksi; kami coba lagi otomatis.',
      ),
      findsOneWidget,
    );
    await _close(t, q);
  });

  testWidgets('QR habis: "Buat QR baru" di tempat, tombol bayar nonaktif', (
    t,
  ) async {
    final checkout = _FakeCheckout(expiresIn: const Duration(seconds: -1));
    final q = await _open(t, checkout: checkout);
    await t.pump(const Duration(seconds: 1)); // tick hitung mundur
    await _frames(t, 600);

    expect(q.expired, isTrue);
    expect(find.text('Buat QR baru'), findsOneWidget);
    expect(_payButton(t).onPressed, isNull);

    checkout.expiresIn = const Duration(minutes: 10);
    await t.tap(find.text('Buat QR baru'));
    await _frames(t, 600);
    expect(checkout.n, 2);
    expect(find.text('INV-2'), findsOneWidget);
    expect(find.text('Buat QR baru'), findsNothing);
    expect(_payButton(t).onPressed, isNotNull);
    await _close(t, q);
  });

  testWidgets('dibayar: membuka struk "Pembayaran Berhasil" dengan INV', (
    t,
  ) async {
    final qris = _FakeQris()..reply = _paid;
    final q = await _open(t, qris: qris);
    await t.tap(find.text('Saya sudah bayar'));
    await _frames(t, 2000);
    expect(find.text('Pembayaran Berhasil'), findsOneWidget);
    expect(find.text('INV-1'), findsOneWidget);
    await _close(t, q);
  });

  testWidgets('Menyiapkan gagal: pesan + Coba lagi di tempat, lalu berhasil', (
    t,
  ) async {
    _tall(t);
    final checkout = _FakeCheckout()..failFirst = true;
    final q = QrisProvider(checkout, _FakeQris());
    await t.pumpWidget(_app(q, const PaymentLauncherPage()));
    await _frames(t, 600);

    expect(find.text('Pembayaran belum bisa disiapkan'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(find.text('Kembali'), findsOneWidget);

    await t.tap(find.text('Coba lagi'));
    await _frames(t, 900);
    expect(checkout.n, 2);
    expect(find.text('Bayar dengan QRIS'), findsOneWidget);
    expect(find.text('INV-2'), findsOneWidget);
    await _close(t, q);
  });

  group('Simpan / Bagikan QR', () {
    const pngMagic = [0x89, 0x50, 0x4E, 0x47];
    Uint8List? savedPng;
    String? savedName;
    String? sharedText;
    var saveResult = QrSaveResult.saved;

    setUp(() {
      savedPng = null;
      savedName = null;
      sharedText = null;
      saveResult = QrSaveResult.saved;
      QrExport.save = (png, name) async {
        savedPng = png;
        savedName = name;
        return saveResult;
      };
      QrExport.share = (png, name, text) async {
        savedPng = png;
        sharedText = text;
      };
    });

    /// Render gambar butuh waktu nyata (bukan jam tes).
    Future<void> tapAndWait(WidgetTester t, String label) async {
      await t.tap(find.text(label));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await _frames(t, 200);
    }

    testWidgets('Simpan QR: PNG ke galeri dengan nama INV, lalu pesan', (
      t,
    ) async {
      final q = await _open(t);
      await tapAndWait(t, 'Simpan QR');
      expect(savedName, 'QRIS-INV-1');
      expect(savedPng!.sublist(0, 4), pngMagic);
      expect(
        find.text(
          'QR tersimpan di galeri. Unggah di aplikasi bank atau e-wallet.',
        ),
        findsOneWidget,
      );
      expect(find.text('Lihat'), findsOneWidget);
      await _close(t, q);
    });

    testWidgets('izin galeri ditolak: pesan arahan', (t) async {
      saveResult = QrSaveResult.permissionDenied;
      final q = await _open(t);
      await tapAndWait(t, 'Simpan QR');
      expect(
        find.text(
          'Izin galeri ditolak. Izinkan di Pengaturan HP, atau pakai Bagikan.',
        ),
        findsOneWidget,
      );
      await _close(t, q);
    });

    testWidgets('Bagikan: PNG + teks nominal, INV, batas bayar', (t) async {
      final q = await _open(t);
      await tapAndWait(t, 'Bagikan');
      expect(savedPng!.sublist(0, 4), pngMagic);
      expect(sharedText, contains('Rp 501'));
      expect(sharedText, contains('INV-1'));
      expect(sharedText, contains('WIB'));
      await _close(t, q);
    });

    testWidgets('QR kedaluwarsa: tombol Simpan/Bagikan disembunyikan', (
      t,
    ) async {
      final q = await _open(
        t,
        checkout: _FakeCheckout(expiresIn: const Duration(seconds: -1)),
      );
      await t.pump(const Duration(seconds: 1));
      await _frames(t, 600);
      expect(find.text('Simpan QR'), findsNothing);
      expect(find.text('Bagikan'), findsNothing);
      await _close(t, q);
    });
  });
}
