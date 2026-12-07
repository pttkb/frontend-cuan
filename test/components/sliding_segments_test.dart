import 'package:cuan_app/components/sliding_segments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _labels = ['Top Gainers', 'Top Losers', 'Top Volume', 'Net Foreign Buy'];

class _Host extends StatefulWidget {
  const _Host();
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int index = 0;
  void setIndex(int i) => setState(() => index = i);
  @override
  Widget build(BuildContext context) => SlidingSegments(
    labels: _labels,
    index: index,
    onChanged: (i) => setState(() => index = i),
  );
}

Widget _app({double width = 800, bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: const _Host()),
      ),
    ),
  ),
);

/// Kotak sorotan (AnimatedPositioned) dalam koordinat layar.
Rect _indicator(WidgetTester t) => t.getRect(
  find.descendant(
    of: find.byType(AnimatedPositioned),
    matching: find.byType(DecoratedBox),
  ),
);

Rect _segment(WidgetTester t, String label) => t.getRect(
  find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
);

void main() {
  testWidgets('sorotan bergeser dan menyesuaikan lebar ke segmen terpilih', (
    t,
  ) async {
    await t.pumpWidget(_app());
    await t.pump(); // ukur posisi segmen
    expect(_indicator(t), _segment(t, 'Top Gainers'));

    await t.tap(find.text('Top Volume'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    final mid = _indicator(t);
    expect(mid.left, greaterThan(_segment(t, 'Top Gainers').left));
    expect(mid.left, lessThan(_segment(t, 'Top Volume').left));

    await t.pumpAndSettle();
    expect(_indicator(t), _segment(t, 'Top Volume'));
    expect(t.takeException(), isNull);
  });

  testWidgets('segmen terpilih digulir ke tengah kalau tidak muat', (t) async {
    await t.pumpWidget(_app(width: 300));
    await t.pump();
    double offset() =>
        t.state<ScrollableState>(find.byType(Scrollable)).position.pixels;
    expect(offset(), 0);

    // Pilih segmen paling kanan (di luar layar) dari luar, seperti swipe daftar.
    t.state<_HostState>(find.byType(_Host)).setIndex(3);
    await t.pumpAndSettle();
    final seg = _segment(t, 'Net Foreign Buy');
    final view = t.getRect(find.byType(SingleChildScrollView));
    expect(offset(), greaterThan(0));
    expect(seg.left, greaterThanOrEqualTo(view.left - 0.5));
    expect(seg.right, lessThanOrEqualTo(view.right + 0.5));
    expect(_indicator(t), seg);
  });

  testWidgets('animasi HP dimatikan: sorotan langsung pindah', (t) async {
    await t.pumpWidget(_app(reduce: true));
    await t.pump();
    await t.tap(find.text('Top Volume'));
    await t.pump();
    await t.pump(); // pengukuran ulang tidak perlu; posisi langsung
    expect(_indicator(t), _segment(t, 'Top Volume'));
  });

  group('DirectionalSwitcher', () {
    Widget sw(int dir, String key, {bool reduce = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: DirectionalSwitcher(
          dir: dir,
          child: Text(key, key: ValueKey(key)),
        ),
      ),
    );

    Offset slideOf(WidgetTester t, String text) => t
        .widget<SlideTransition>(
          find
              .ancestor(
                of: find.text(text),
                matching: find.byType(SlideTransition),
              )
              .first, // terdekat (bukan transisi route)
        )
        .position
        .value;

    for (final dir in [1, -1]) {
      testWidgets('dir $dir: daftar baru masuk dari sisi yang benar', (
        t,
      ) async {
        await t.pumpWidget(sw(dir, 'A'));
        await t.pumpWidget(sw(dir, 'B'));
        await t.pump(const Duration(milliseconds: 100));
        expect(slideOf(t, 'B').dx.sign, dir.toDouble()); // masuk
        expect(slideOf(t, 'A').dx.sign, -dir.toDouble()); // keluar
        await t.pumpAndSettle();
        expect(find.text('A'), findsNothing);
      });
    }

    testWidgets('key sama tidak beranimasi; animasi mati langsung ganti', (
      t,
    ) async {
      await t.pumpWidget(sw(1, 'A'));
      await t.pumpWidget(sw(1, 'A'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('A'), findsOneWidget);

      await t.pumpWidget(sw(1, 'A', reduce: true));
      await t.pumpWidget(sw(1, 'B', reduce: true));
      expect(find.text('A'), findsNothing);
      expect(find.byType(AnimatedSwitcher), findsNothing);
    });
  });
}
