import 'package:cuan_app/components/chart_status_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pesan terpanjang yang mungkin tampil di sini (koneksi putus dan kuota data habis).
const _reasons = <String>[
  'Tidak bisa terhubung ke server. Periksa koneksi internet kamu.',
  'Batas data saham hari ini sudah tercapai. Coba lagi besok.',
];

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: child),
    ),
  ),
);

void main() {
  for (final String reason in _reasons) {
    testWidgets('gagal: alasannya ikut tampil ("$reason")', (t) async {
      await t.pumpWidget(
        _app(ChartStatusView(loading: false, error: reason, onRetry: () {})),
      );
      expect(find.text('Chart gagal dimuat'), findsOneWidget);
      expect(find.text(reason), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    // 320 x 200: tempat chart IHSG di Home, di HP paling kecil.
    for (final double scale in <double>[1, 1.3, 2]) {
      testWidgets('muat di kotak chart Home, huruf ${scale}x ("$reason")', (t) async {
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        int retries = 0;
        await t.pumpWidget(
          _app(
            textScale: scale,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: SizedBox(
                height: 200,
                child: ChartStatusView(
                  loading: false,
                  error: reason,
                  onRetry: () => retries++,
                ),
              ),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.text('Coba lagi'));
        await t.pump();
        await t.tap(find.text('Coba lagi'));
        expect(retries, 1);
      });
    }
  }

  testWidgets('tidak gagal: tidak ada alasan yang tampil', (t) async {
    await t.pumpWidget(_app(const ChartStatusView(loading: false)));
    expect(find.text('Belum ada data chart'), findsOneWidget);
    expect(find.text('Chart gagal dimuat'), findsNothing);
  });
}
