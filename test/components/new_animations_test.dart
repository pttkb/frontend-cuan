import 'package:cuan_app/components/chip_segment_row.dart';
import 'package:cuan_app/components/watch_star.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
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

    testWidgets('warna sorotan mengikuti latar di belakang barisnya', (t) async {
      Future<void> check({Color? background}) async {
        await t.pumpWidget(
          _host(
            ChipSegmentRow(
              items: ranges,
              selectedIndex: 0,
              onSelected: (_) {},
              background: background,
            ),
          ),
        );
        final theme = Theme.of(t.element(find.byType(ChipSegmentRow)));
        final box = t.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(IgnorePointer),
                matching: find.byType(DecoratedBox),
              )
              .last,
        );
        expect(
          (box.decoration as BoxDecoration).color,
          Color.alphaBlend(
            theme.colorScheme.primary.withValues(alpha: .12),
            background ?? theme.scaffoldBackgroundColor,
          ),
        );
      }

      await check(); // langsung di atas halaman
      await check(background: Colors.orange); // di atas kartu
    });
  });
}
