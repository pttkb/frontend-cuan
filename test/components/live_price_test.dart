import 'package:cuan_app/components/live_price.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _price(double? v, {Object id = 'BBCA', bool reduce = false}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Center(
          child: LivePriceText(
            id: id,
            value: v,
            text: v == null ? '-' : v.toStringAsFixed(0),
          ),
        ),
      ),
    );

/// Warna latar kedip saat ini (null = tidak berkedip).
Color? _flashColor(WidgetTester t) {
  final box = t.widget<DecoratedBox>(
    find
        .descendant(
          of: find.byType(LivePriceText),
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  return (box.decoration as BoxDecoration).color;
}

/// Opasitas efektif [f]: hasil kali semua lapisan pudar di atasnya
/// (FadeTransition dan Opacity), termasuk transisi route.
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

void main() {
  group('LivePriceText', () {
    testWidgets('naik: angka bergulir dan latar berkedip hijau lalu pudar', (
      t,
    ) async {
      await t.pumpWidget(_price(6000));
      expect(_flashColor(t), isNull);

      await t.pumpWidget(_price(6025));
      await t.pump(const Duration(milliseconds: 100));
      // Dua angka sedang bergulir bersamaan.
      expect(find.text('6000'), findsOneWidget);
      expect(find.text('6025'), findsOneWidget);
      final c = _flashColor(t)!;
      expect(c.g, greaterThan(c.r)); // hijau

      await t.pumpAndSettle();
      expect(find.text('6000'), findsNothing);
      expect(_flashColor(t), isNull);
    });

    testWidgets('turun: berkedip merah', (t) async {
      await t.pumpWidget(_price(6000));
      await t.pumpWidget(_price(5975));
      await t.pump(const Duration(milliseconds: 100));
      final c = _flashColor(t)!;
      expect(c.r, greaterThan(c.g));
      await t.pumpAndSettle();
    });

    testWidgets('ganti saham (id beda) tidak berkedip', (t) async {
      await t.pumpWidget(_price(6000, id: 'BBCA'));
      await t.pumpWidget(_price(690, id: 'BRPT'));
      await t.pump(const Duration(milliseconds: 100));
      expect(_flashColor(t), isNull);
      await t.pumpAndSettle();
    });

    testWidgets('animasi HP dimatikan: angka langsung berganti tanpa kedip', (
      t,
    ) async {
      await t.pumpWidget(_price(6000, reduce: true));
      await t.pumpWidget(_price(6025, reduce: true));
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('6000'), findsNothing);
      expect(find.text('6025'), findsOneWidget);
      expect(_flashColor(t), isNull);
    });
  });

  group('StaggerIn', () {
    Widget list({required bool animate, bool reduce = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Column(
          children: [
            for (var i = 0; i < 3; i++)
              StaggerIn(index: i, animate: animate, child: Text('baris $i')),
          ],
        ),
      ),
    );

    double opacity(WidgetTester t, String text) => _visible(t, find.text(text));

    testWidgets('baris muncul berurutan', (t) async {
      await t.pumpWidget(list(animate: true));
      await t.pump(const Duration(milliseconds: 60));
      // Baris 0 sudah mulai, baris 2 masih menunggu gilirannya.
      expect(opacity(t, 'baris 0'), greaterThan(opacity(t, 'baris 2')));
      expect(opacity(t, 'baris 2'), 0);
      await t.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        expect(opacity(t, 'baris $i'), 1);
      }
    });

    testWidgets('animate false atau animasi HP dimatikan: langsung tampil', (
      t,
    ) async {
      await t.pumpWidget(list(animate: false));
      expect(opacity(t, 'baris 2'), 1);
      await t.pumpWidget(Container());
      await t.pumpWidget(list(animate: true, reduce: true));
      await t.pump();
      expect(opacity(t, 'baris 2'), 1);
    });
  });

  test('StaggerWindow: hanya baris awal, dalam jendela waktu', () {
    final w = StaggerWindow(maxItems: 3);
    w.mark(hasData: false);
    expect(w.shouldAnimate(0), isFalse); // belum ada data
    w.mark(hasData: true);
    expect(w.shouldAnimate(0), isTrue);
    expect(w.shouldAnimate(2), isTrue);
    expect(w.shouldAnimate(3), isFalse); // di luar maxItems
    final w2 = StaggerWindow(window: Duration.zero)..mark(hasData: true);
    expect(w2.shouldAnimate(0), isFalse); // jendela sudah lewat
  });
}
