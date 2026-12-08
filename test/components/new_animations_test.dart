import 'package:cuan_app/components/chip_segment_row.dart';
import 'package:cuan_app/components/fade_through.dart';
import 'package:cuan_app/components/watch_star.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opasitas efektif [f]: hasil kali semua lapisan pudar di atasnya.
double _visible(WidgetTester t, Finder f) {
  var v = 1.0;
  for (final w in t.widgetList(
    find.ancestor(
      of: f,
      matching: find.byWidgetPredicate(
        (w) => w is FadeTransition || w is Opacity,
      ),
    ),
  )) {
    v *= w is FadeTransition ? w.opacity.value : (w as Opacity).opacity;
  }
  return v;
}

Widget _host(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('FadeThroughSwitcher (pindah tab menu bawah)', () {
    Widget page(String name, {bool reduce = false}) => _host(
      FadeThroughSwitcher(
        child: KeyedSubtree(key: ValueKey(name), child: Text(name)),
      ),
      reduce: reduce,
    );

    double scaleOf(WidgetTester t, String text) => t
        .widget<ScaleTransition>(
          find
              .ancestor(
                of: find.text(text),
                matching: find.byType(ScaleTransition),
              )
              .first,
        )
        .scale
        .value;

    testWidgets('lama pudar dulu, baru masuk pudar + membesar', (t) async {
      await t.pumpWidget(page('HOME'));
      await t.pumpWidget(page('MARKET'));

      await t.pump(const Duration(milliseconds: 50));
      expect(_visible(t, find.text('HOME')), inExclusiveRange(0, 1));
      expect(_visible(t, find.text('MARKET')), 0); // menunggu lama hilang

      await t.pump(const Duration(milliseconds: 150));
      expect(_visible(t, find.text('HOME')), 0);
      expect(_visible(t, find.text('MARKET')), inExclusiveRange(0, 1));
      expect(scaleOf(t, 'MARKET'), inExclusiveRange(.94, 1));

      await t.pumpAndSettle();
      expect(find.text('HOME'), findsNothing);
      expect(_visible(t, find.text('MARKET')), 1);
    });

    testWidgets('halaman yang keluar tidak dibuat ulang di tengah transisi', (
      t,
    ) async {
      var homeInits = 0;
      Widget app(String name) => _host(
        FadeThroughSwitcher(
          child: KeyedSubtree(
            key: ValueKey(name),
            child: name == 'HOME'
                ? _Counted(onInit: () => homeInits++, label: 'HOME')
                : Text(name),
          ),
        ),
      );
      await t.pumpWidget(app('HOME'));
      expect(homeInits, 1);
      await t.pumpWidget(app('MARKET'));
      await t.pump(const Duration(milliseconds: 50));
      expect(homeInits, 1); // state Home dipertahankan selama memudar
      await t.pumpAndSettle();
      expect(homeInits, 1);
    });

    testWidgets('animasi HP dimatikan: langsung berganti', (t) async {
      await t.pumpWidget(page('HOME', reduce: true));
      await t.pumpWidget(page('MARKET', reduce: true));
      expect(find.text('HOME'), findsNothing);
      expect(find.byType(AnimatedSwitcher), findsNothing);
    });
  });

  group('WatchStar', () {
    Widget star(bool active, {bool reduce = false}) => _host(
      WatchStar(active: active, inactiveColor: Colors.black),
      reduce: reduce,
    );

    double iconScale(WidgetTester t) => t
        .widget<ScaleTransition>(
          find
              .ancestor(
                of: find.byType(Icon),
                matching: find.byType(ScaleTransition),
              )
              .first,
        )
        .scale
        .value;

    double ringOpacity(WidgetTester t) => t
        .widget<FadeTransition>(
          find
              .descendant(
                of: find.byType(WatchStar),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    testWidgets('ditambahkan: bintang pop dan cincin memancar', (t) async {
      await t.pumpWidget(star(false));
      expect(find.byIcon(Icons.star_border), findsOneWidget);
      expect(ringOpacity(t), 0);

      await t.pumpWidget(star(true));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byIcon(Icons.star), findsOneWidget);
      expect(iconScale(t), isNot(1.0));
      expect(ringOpacity(t), greaterThan(0));

      await t.pumpAndSettle();
      expect(iconScale(t), 1);
      expect(ringOpacity(t), 0);
    });

    testWidgets('dihapus, dibuka sudah aktif, atau animasi mati: tanpa pop', (
      t,
    ) async {
      await t.pumpWidget(star(true));
      await t.pump(const Duration(milliseconds: 100));
      expect(iconScale(t), 1); // halaman dibuka saat sudah di watchlist

      await t.pumpWidget(star(false));
      await t.pump(const Duration(milliseconds: 100));
      expect(iconScale(t), 1);

      await t.pumpWidget(star(false, reduce: true));
      await t.pumpWidget(star(true, reduce: true));
      await t.pump(const Duration(milliseconds: 100));
      expect(iconScale(t), 1);
      expect(ringOpacity(t), 0);
    });
  });

  group('ChipSegmentRow (timeframe chart)', () {
    const ranges = ['1m', '5m', '15m', '30m', '1H', '1D', '1W', '1M'];

    Widget row(int selected, ValueChanged<int> onSelected) => _host(
      SizedBox(
        width: 400,
        child: ChipSegmentRow(
          items: ranges,
          selectedIndex: selected,
          onSelected: onSelected,
        ),
      ),
    );

    Rect highlight(WidgetTester t) => t.getRect(
      find
          .descendant(
            of: find.byType(IgnorePointer),
            matching: find.byType(DecoratedBox),
          )
          .last,
    );

    Rect chip(WidgetTester t, String label) => t.getRect(
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
    );

    testWidgets('sorotan meluncur ke chip terpilih', (t) async {
      var selected = 5; // 1D
      final picked = <int>[];
      Future<void> build() => t.pumpWidget(
        row(selected, (i) {
          picked.add(i);
          selected = i;
        }),
      );
      await build();
      expect(highlight(t).left, moreOrLessEquals(chip(t, '1D').left));

      // Pilih chip yang sudah terpilih: diabaikan.
      await t.tap(find.text('1D'));
      expect(picked, isEmpty);

      await t.tap(find.text('5m'));
      await build();
      await t.pump(const Duration(milliseconds: 100));
      final mid = highlight(t).left;
      expect(mid, lessThan(chip(t, '1D').left));
      expect(mid, greaterThan(chip(t, '5m').left));

      await t.pumpAndSettle();
      expect(picked, [1]);
      expect(highlight(t).left, moreOrLessEquals(chip(t, '5m').left));
      expect(highlight(t).width, moreOrLessEquals(chip(t, '5m').width));
    });
  });
}

class _Counted extends StatefulWidget {
  const _Counted({required this.onInit, required this.label});
  final VoidCallback onInit;
  final String label;
  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => Text(widget.label);
}
