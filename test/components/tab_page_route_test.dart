import 'package:cuan_app/components/tab_page_route.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransition;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _tag = 'stock-tabs:BBCA';
const _tabs = [
  Tab(text: 'Ringkasan'),
  Tab(text: 'Key Statistics'),
  Tab(text: 'Informasi Broker'),
];

/// Halaman "Key Statistics": strip tab di bawah AppBar, tab 1 aktif.
class _Stats extends StatelessWidget {
  const _Stats();
  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    initialIndex: 1,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('BBCA'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(48),
          child: TabStripHero(
            tag: _tag,
            tabBar: TabBar(tabs: _tabs),
          ),
        ),
      ),
      body: const Center(child: Text('STATS')),
    ),
  );
}

/// Halaman detail: strip tab di tengah layar, tab [index] aktif.
Widget _app({int index = 0, bool reduce = false}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
    child: child!,
  ),
  home: DefaultTabController(
    length: 3,
    initialIndex: index,
    child: Builder(
      builder: (context) => Scaffold(
        body: Column(
          children: [
            const SizedBox(height: 300, child: Center(child: Text('CHART'))),
            const TabStripHero(
              tag: _tag,
              tabBar: TabBar(tabs: _tabs),
            ),
            TextButton(
              onPressed: () => pushTabPage<int>(
                context,
                (_) => const _Stats(),
                dir: index > 1 ? -1 : 1,
              ),
              child: const Text('BUKA'),
            ),
          ],
        ),
      ),
    ),
  ),
);

/// Posisi indikator strip yang sedang terbang (null kalau tidak ada).
double? _flyingIndicator(WidgetTester t) {
  for (final bar in t.widgetList<TabBar>(find.byType(TabBar))) {
    final c = bar.controller;
    if (c != null) return c.animation!.value; // hanya shuttle pakai controller
  }
  return null;
}

/// Geseran horizontal total halaman yang memuat [text].
double _slideDx(WidgetTester t, String text) => t
    .widgetList<SlideTransition>(
      find.ancestor(
        of: find.text(text),
        matching: find.byType(SlideTransition),
      ),
    )
    .fold(0.0, (sum, s) => sum + s.position.value.dx);

void main() {
  testWidgets(
    'Ringkasan → Key Statistics: indikator meluncur, halaman searah',
    (t) async {
      await t.pumpWidget(_app());
      await t.tap(find.text('BUKA'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));

      final v = _flyingIndicator(t);
      expect(v, isNotNull);
      expect(v, inExclusiveRange(0, 1)); // di antara Ringkasan dan Key Stats
      expect(_slideDx(t, 'STATS'), greaterThan(0)); // masuk dari kanan
      expect(_slideDx(t, 'CHART'), lessThan(0)); // halaman lama ke kiri
      // Halaman lama berlatar warna halaman, bukan hitam, selama pudar-silang.
      final bg = Theme.of(
        t.element(find.text('CHART')),
      ).scaffoldBackgroundColor;
      expect(
        t
            .widgetList<ColoredBox>(
              find.ancestor(
                of: find.text('CHART'),
                matching: find.byType(ColoredBox),
              ),
            )
            .map((b) => b.color),
        contains(bg),
      );

      await t.pumpAndSettle();
      expect(_flyingIndicator(t), isNull);
      expect(find.text('STATS'), findsOneWidget);

      // Kembali: indikator meluncur balik, tanpa error.
      t.state<NavigatorState>(find.byType(Navigator)).pop(0);
      await t.pump();
      await t.pump(const Duration(milliseconds: 120));
      expect(_flyingIndicator(t), inExclusiveRange(0, 1));
      await t.pumpAndSettle();
      expect(find.text('STATS'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('dari Informasi Broker: masuk dari kiri, indikator 2 → 1', (
    t,
  ) async {
    await t.pumpWidget(_app(index: 2));
    await t.tap(find.text('BUKA'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(_flyingIndicator(t), inExclusiveRange(1, 2));
    expect(_slideDx(t, 'STATS'), lessThan(0));
    expect(_slideDx(t, 'CHART'), greaterThan(0));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('animasi HP dimatikan: route biasa tanpa geser', (t) async {
    await t.pumpWidget(_app(reduce: true));
    await t.tap(find.text('BUKA'));
    await t.pumpAndSettle();
    final route = ModalRoute.of(t.element(find.text('STATS')));
    expect(route, isA<MaterialPageRoute>());
    expect(route, isNot(isA<TabPageRoute>()));
  });

  testWidgets(
    'iOS tetap transisi bawaan (geser-kembali jalan)',
    (t) async {
      await t.pumpWidget(_app());
      await t.tap(find.text('BUKA'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final cupertino = find.ancestor(
        of: find.text('STATS'),
        matching: find.byType(CupertinoPageTransition),
      );
      expect(
        cupertino,
        defaultTargetPlatform == TargetPlatform.iOS
            ? findsOneWidget
            : findsNothing,
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
