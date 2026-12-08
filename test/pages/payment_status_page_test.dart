import 'package:cuan_app/components/success_check.dart';
import 'package:cuan_app/pages/payments/payment_status_page.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

PaymentReceipt _receipt({
  PaymentState status = PaymentState.success,
  String? invoiceNumber = 'INV-4F2A9C01BE',
}) => PaymentReceipt(
  amount: 150000,
  methodLabel: 'QRIS',
  status: status,
  // 03:30 UTC = 10:30 WIB, tidak tergantung zona waktu mesin tes.
  transTime: DateTime.utc(2026, 10, 16, 3, 30),
  planTitle: 'Analisis Fundamental Saham Perbankan Kuartal III 2026',
  itemLabel: 'Journal',
  invoiceNumber: invoiceNumber,
  orderId: 'd6fee3e8-f811-4b17-8b21-ee83be6b8dbd',
);

/// Maju per frame 16 ms seperti di HP (satu `pump` panjang = satu frame).
Future<void> _settle(WidgetTester t, [int ms = 2000]) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

/// Layar tinggi supaya seluruh struk dan tombol terbangun.
void _tall(WidgetTester t) {
  t.view.physicalSize = const Size(400, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Widget _app(PaymentReceipt r, {bool reduce = false}) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
    child: child!,
  ),
  home: PaymentStatusPage(receipt: r),
);

void main() {
  testWidgets('struk berbahasa Indonesia, jam WIB, nomor invoice INV', (
    t,
  ) async {
    _tall(t);
    await t.pumpWidget(_app(_receipt()));
    await _settle(t);

    expect(find.text('Pembayaran Berhasil'), findsOneWidget);
    expect(find.text('Berhasil'), findsOneWidget);
    expect(find.text('Rp 150.000'), findsOneWidget);
    expect(find.text('16 Okt 2026, 10:30 WIB'), findsOneWidget);
    expect(find.text('INV-4F2A9C01BE'), findsOneWidget);
    // UUID tidak tampil kalau nomor invoice ada (dulu "Order ID" UUID).
    expect(find.text('d6fee3e8-f811-4b17-8b21-ee83be6b8dbd'), findsNothing);
    expect(find.text('Butuh bantuan?'), findsOneWidget);
    for (final en in ['Payment Success!', 'Payment Status', 'Order ID']) {
      expect(find.text(en), findsNothing, reason: en);
    }
  });

  testWidgets('nomor invoice bisa disalin', (t) async {
    _tall(t);
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await t.pumpWidget(_app(_receipt()));
    await _settle(t);
    await t.tap(find.byTooltip('Salin nomor invoice'));
    await t.pump();
    expect(copied, 'INV-4F2A9C01BE');
    expect(find.text('Nomor invoice disalin'), findsOneWidget);
  });

  testWidgets('label tetap 1 baris di HP sempit walau isi panjang', (t) async {
    t.view.physicalSize = const Size(320, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(_receipt(invoiceNumber: null)));
    await _settle(t);

    expect(t.takeException(), isNull); // tidak ada overflow
    // Label pendek dipakai karena font tes (Ahem) jauh lebih lebar dari
    // font asli.
    final oneLine = t.getSize(find.text('Total')).height;
    expect(t.getSize(find.text('Journal')).height, oneLine);
    // Tanpa nomor invoice: cadangan ke id invoice, tampil utuh.
    expect(find.text('d6fee3e8-f811-4b17-8b21-ee83be6b8dbd'), findsOneWidget);
  });

  testWidgets('centang tergambar bertahap, lalu teks menyusul', (t) async {
    _tall(t);
    await t.pumpWidget(_app(_receipt()));
    await t.pump(const Duration(milliseconds: 16));
    final fade = t.widget<FadeTransition>(
      find
          .ancestor(
            of: find.text('Pembayaran Berhasil'),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(fade.opacity.value, lessThan(1));
    expect(find.byType(SuccessCheck), findsOneWidget);
    await _settle(t);
    expect(fade.opacity.value, 1);
  });

  testWidgets('gagal: judul, ikon silang, ejaan "kedaluwarsa"', (t) async {
    _tall(t);
    await t.pumpWidget(_app(_receipt(status: PaymentState.failed)));
    await _settle(t);
    expect(find.text('Pembayaran Gagal'), findsOneWidget);
    expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
    expect(find.byType(SuccessCheck), findsNothing);
    expect(find.textContaining('kedaluwarsa'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsOneWidget);
  });
}
