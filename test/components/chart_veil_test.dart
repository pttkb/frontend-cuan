import 'package:cuan_app/components/chart_veil.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(
    WidgetTester t, {
    required Object? shown,
    bool loading = false,
    bool reduce = false,
    VoidCallback? onTapChart,
  }) => t.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Scaffold(
          body: Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTapChart,
                ),
              ),
              Positioned.fill(
                child: ChartVeil(shown: shown, loading: loading),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Finder box() => find.descendant(of: find.byType(ChartVeil), matching: find.byType(ColoredBox));

  /// Seberapa tertutup: 0 = chart terlihat penuh, 1 = tidak terlihat.
  double veil(WidgetTester t) => box().evaluate().isEmpty ? 0 : t.widget<ColoredBox>(box()).color.a;

  Future<void> settle(WidgetTester t) async {
    for (int i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('memuat: meredup, chart lama tetap terlihat; batal memuat: terang lagi', (t) async {
    await show(t, shown: '1D');
    await settle(t);
    expect(box(), findsNothing, reason: 'tidak ada lapisan di atas WebView selagi terlihat penuh');

    await show(t, shown: '1D', loading: true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    expect(veil(t), inExclusiveRange(0, .55));
    await settle(t);
    expect(veil(t), closeTo(.55, .01));

    await show(t, shown: '1D');
    await settle(t);
    expect(box(), findsNothing);
  });

  testWidgets('isi baru: mulai tertutup, lalu terbuka perlahan', (t) async {
    await show(t, shown: '1D');
    await settle(t);
    await show(t, shown: '15m');
    expect(veil(t), 1);
    await t.pump(const Duration(milliseconds: 250));
    expect(veil(t), inExclusiveRange(0, 1));
    await settle(t);
    expect(box(), findsNothing);
  });

  testWidgets('warnanya warna halaman, dan sentuhan tetap sampai ke chart', (t) async {
    int taps = 0;
    await show(t, shown: '1D', loading: true, onTapChart: () => taps++);
    await settle(t);
    final ThemeData theme = Theme.of(t.element(box()));
    expect(
      t.widget<ColoredBox>(box()).color.withValues(alpha: 1),
      theme.scaffoldBackgroundColor.withValues(alpha: 1),
    );
    expect(t.getSize(box()), t.getSize(find.byType(Scaffold)));
    await t.tapAt(const Offset(200, 200));
    expect(taps, 1);
  });

  testWidgets('animasi dimatikan di HP: langsung, tanpa memudar', (t) async {
    await show(t, shown: '1D', reduce: true);
    expect(box(), findsNothing);
    await show(t, shown: '1D', loading: true, reduce: true);
    await t.pump();
    expect(veil(t), closeTo(.55, .01));
    await show(t, shown: '15m', reduce: true);
    await t.pump();
    expect(box(), findsNothing);
  });
}
