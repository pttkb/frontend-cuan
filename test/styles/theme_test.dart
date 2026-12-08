import 'package:cuan_app/components/price_change.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + .05 : lb + .05) / (la > lb ? lb + .05 : la + .05);
}

void main() {
  final modes = {
    'terang': (AppTheme.light, MarketColors.light),
    'gelap': (AppTheme.dark, MarketColors.dark),
  };

  group('F5 tema', () {
    modes.forEach((name, m) {
      final (theme, _) = m;
      final cs = theme.colorScheme;
      // ignore: deprecated_member_use
      final page = cs.background;

      test('$name: track/latar chip beda dari kartu dan halaman', () {
        expect(cs.surfaceContainerHighest, isNot(cs.surface));
        expect(cs.surfaceContainerHighest, isNot(page));
        expect(cs.surfaceContainerHigh, isNot(cs.surface));
        expect(
          theme.progressIndicatorTheme.linearTrackColor,
          cs.surfaceContainerHighest,
        );
      });

      test('$name: teks teal & teks di atas teal ≥4,5:1', () {
        expect(_contrast(cs.primary, page), greaterThanOrEqualTo(4.5));
        expect(_contrast(cs.onPrimary, cs.primary), greaterThanOrEqualTo(4.5));
      });

      test('$name: teks sekunder ≥4,5:1 di kartu dan halaman', () {
        for (final bg in [cs.surface, page]) {
          expect(_contrast(cs.onSurfaceVariant, bg), greaterThanOrEqualTo(4.5));
        }
      });

      test('$name: isian berlatar sesuai mode, hint terbaca', () {
        final fill = theme.inputDecorationTheme.fillColor!;
        expect(fill, cs.surfaceContainerHigh);
        expect(_contrast(cs.onSurface, fill), greaterThanOrEqualTo(4.5));
        expect(
          _contrast(theme.inputDecorationTheme.hintStyle!.color!, fill),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('$name: checkbox kosong bergaris, dicentang terisi', () {
        final cb = theme.checkboxTheme;
        expect(cb.fillColor!.resolve({}), Colors.transparent);
        expect(cb.fillColor!.resolve({WidgetState.selected}), cs.primary);
        expect(
          cb.fillColor!.resolve({WidgetState.selected, WidgetState.disabled}),
          isNot(cs.primary),
        );
        final side = WidgetStateProperty.resolveAs(cb.side, {})!;
        expect(side.color, cs.onSurfaceVariant);
        final err = WidgetStateProperty.resolveAs(cb.side, {
          WidgetState.error,
        })!;
        expect(err.color, cs.error);
      });

      test('$name: ikon status bar & navigasi sistem sesuai mode', () {
        final o = theme.appBarTheme.systemOverlayStyle!;
        final dark = cs.brightness == Brightness.light;
        expect(
          o.statusBarIconBrightness,
          dark ? Brightness.dark : Brightness.light,
        );
        expect(
          o.systemNavigationBarIconBrightness,
          dark ? Brightness.dark : Brightness.light,
        );
      });

      test('$name: menu bawah: indikator terlihat, label aktif/tidak beda', () {
        final nav = theme.navigationBarTheme;
        expect(nav.indicatorColor!.a, greaterThan(0));
        expect(nav.indicatorColor, isNot(cs.surface));
        expect(
          nav.labelTextStyle!.resolve({WidgetState.selected})!.color,
          isNot(nav.labelTextStyle!.resolve({})!.color),
        );
      });
    });
  });

  group('F4 warna pasar', () {
    modes.forEach((name, m) {
      final (theme, market) = m;
      final cs = theme.colorScheme;
      // ignore: deprecated_member_use
      final page = cs.background;

      test('$name: terdaftar di tema', () {
        expect(theme.extension<MarketColors>(), market);
      });

      test('$name: naik/turun/datar/broker ≥4,5:1 di kartu dan halaman', () {
        for (final bg in [cs.surface, page]) {
          for (final c in [
            market.up,
            market.down,
            market.flat,
            market.local,
            market.foreign,
            market.bumn,
          ]) {
            expect(_contrast(c, bg), greaterThanOrEqualTo(4.5), reason: '$c');
          }
        }
      });
    });

    test('forChange dan arrowFor: 0 / kosong netral tanpa panah', () {
      const m = MarketColors.light;
      expect(m.forChange(5), m.up);
      expect(m.forChange(-1), m.down);
      expect(m.forChange(0), m.flat);
      expect(m.forChange(null), m.flat);
      expect(MarketColors.arrowFor(0), isNull);
      expect(MarketColors.arrowFor(3), Icons.arrow_drop_up);
      expect(MarketColors.arrowFor(-3), Icons.arrow_drop_down);
    });
  });

  group('PriceChange', () {
    test('format: tanda hanya bila bukan 0', () {
      expect(PriceChange.format(25, 0.41), '+25  (+0.41%)');
      expect(PriceChange.format(-25, -0.41), '-25  (-0.41%)');
      expect(PriceChange.format(0, 0), '0  (0.00%)');
      expect(PriceChange.format(-0.2, -0.001), '0  (0.00%)'); // dibulatkan
      expect(PriceChange.format(null, null), '-  (-)');
    });

    Future<void> pump(WidgetTester t, double change, double pct) =>
        t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: PriceChange(change: change, pct: pct),
            ),
          ),
        );

    testWidgets('naik: panah atas hijau', (t) async {
      await pump(t, 25, .41);
      expect(find.byIcon(Icons.arrow_drop_up), findsOneWidget);
      final text = t.widget<Text>(find.text('+25  (+0.41%)'));
      expect(text.style!.color, MarketColors.light.up);
    });

    testWidgets('turun: panah bawah merah', (t) async {
      await pump(t, -25, -.41);
      expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
      final text = t.widget<Text>(find.text('-25  (-0.41%)'));
      expect(text.style!.color, MarketColors.light.down);
    });

    testWidgets('0: abu tanpa panah (dulu hijau "+0")', (t) async {
      await pump(t, 0, 0);
      expect(find.byType(Icon), findsNothing);
      final text = t.widget<Text>(find.text('0  (0.00%)'));
      expect(text.style!.color, MarketColors.light.flat);
    });
  });
}
