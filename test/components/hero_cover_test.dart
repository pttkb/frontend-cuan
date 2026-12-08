import 'package:cuan_app/components/hero_cover.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransition;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Gambar network tidak tersedia di tes → errorBuilder HeroCover yang tampil.
const _url = 'https://example.invalid/cover.png';

/// Halaman tujuan: cover 16:9 dengan bentuk [dest], lalu judul bertahap.
class _Detail extends StatelessWidget {
  const _Detail({required this.tag, required this.dest});
  final String? tag;
  final HeroCover dest;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: ListView(
      children: [
        const RouteReveal(start: .4, child: Text('JUDUL')),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: CoverHero(tag: tag, child: dest),
        ),
      ],
    ),
  );
}

Widget _app({
  bool reduceMotion = false,
  HeroCover dest = const HeroCover(url: _url),
  bool tagOnDetail = true,
}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: child!,
  ),
  home: Builder(
    builder: (context) {
      Widget card(String section) {
        final tag = heroCoverTag('journal', section, 'j1');
        return SizedBox(
          width: 120,
          height: 210,
          child: GestureDetector(
            key: ValueKey(section),
            onTap: () => pushHeroCover(
              context,
              (_) => _Detail(tag: tagOnDetail ? tag : null, dest: dest),
            ),
            child: CoverHero(
              tag: tag,
              child: const HeroCover(url: _url, scrim: 1),
            ),
          ),
        );
      }

      // Item yang sama di dua daftar: tag harus berbeda.
      return Scaffold(body: Row(children: [card('all'), card('free')]));
    },
  ),
);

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

double _opacityOf(WidgetTester t, String text) => _visible(t, find.text(text));

List<HeroCover> _flying(WidgetTester t, bool Function(HeroCover) mid) =>
    t.widgetList<HeroCover>(find.byType(HeroCover)).where(mid).toList();

void main() {
  testWidgets('tag beda per daftar; cover terbang dengan gradien memudar', (
    t,
  ) async {
    await t.pumpWidget(_app(dest: const HeroCover(url: _url, blur: 3)));
    expect(t.takeException(), isNull); // tidak ada duplikat tag hero

    await t.tap(find.byKey(const ValueKey('free')));
    await t.pump(); // route mulai
    await t.pump(const Duration(milliseconds: 200)); // tengah terbang

    // Shuttle di overlay: gradien di antara kartu dan tujuan. Blur (mahal)
    // belum digambar di tengah penerbangan, sigma tidak dianimasikan.
    final flying = _flying(t, (c) => c.scrim > 0 && c.scrim < 1);
    expect(flying, hasLength(1));
    expect(flying.single.blur, 3);
    expect(flying.single.blurOpacity, 0);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(_opacityOf(t, 'JUDUL'), lessThan(1)); // judul muncul bertahap

    // Menjelang mendarat: versi blur mulai memudar masuk.
    await t.pump(const Duration(milliseconds: 100));
    final landing = _flying(t, (c) => c.blurOpacity > 0 && c.blurOpacity < 1);
    expect(landing, hasLength(1));

    await t.pumpAndSettle();
    final dest = t.widget<HeroCover>(
      find.descendant(
        of: find.byType(_Detail),
        matching: find.byType(HeroCover),
      ),
    );
    expect(dest.scrim, 0);
    expect(dest.blur, 3);
    expect(_opacityOf(t, 'JUDUL'), 1);

    // Kembali: terbang balik ke kartu (urutan terbalik) tanpa error.
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(_flying(t, (c) => c.scrim > 0 && c.scrim < 1), hasLength(1));
    expect(_opacityOf(t, 'JUDUL'), lessThan(1));
    await t.pumpAndSettle();
    expect(find.byType(_Detail), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('kartu ke header selebar layar: sudut mengecil, gradien tetap', (
    t,
  ) async {
    // Seperti Modul → detail playlist: header radius 0 dengan gradien.
    await t.pumpWidget(
      _app(dest: const HeroCover(url: _url, scrim: 1, radius: 0)),
    );
    await t.tap(find.byKey(const ValueKey('all')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));

    final flying = _flying(t, (c) => c.radius > 0 && c.radius < 16);
    expect(flying, hasLength(1));
    expect(flying.single.scrim, 1);

    await t.pumpAndSettle();
    expect(find.byType(ClipRect), findsWidgets); // header radius 0 → ClipRect
    expect(t.takeException(), isNull);
  });

  testWidgets('CoverHero tanpa tag tampil biasa tanpa Hero', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 160,
          height: 90,
          child: CoverHero(tag: null, child: HeroCover(url: _url)),
        ),
      ),
    );
    expect(find.byType(Hero), findsNothing);
    expect(find.byType(HeroCover), findsOneWidget);
  });

  testWidgets('tujuan tanpa tag (dibuka dari tempat lain) tidak error', (
    t,
  ) async {
    await t.pumpWidget(_app(tagOnDetail: false));
    await t.tap(find.byKey(const ValueKey('all')));
    await t.pumpAndSettle();
    expect(find.byType(_Detail), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('animasi HP dimatikan: RouteReveal langsung tampil penuh', (
    t,
  ) async {
    await t.pumpWidget(_app(reduceMotion: true));
    await t.tap(find.byKey(const ValueKey('all')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('JUDUL'), findsOneWidget);
    // RouteReveal tidak membungkus apa pun: judul langsung tampil penuh.
    expect(
      find.descendant(
        of: find.byType(RouteReveal),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    await t.pumpAndSettle();
  });

  testWidgets('VideoDetailSkeleton tanpa cover bisa dipasang di ListView', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: const [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: HeroCover(url: _url),
              ),
              VideoDetailSkeleton(cover: false),
            ],
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.bySemanticsLabel('Memuat video'), findsOneWidget);
  });

  testWidgets(
    'route Android memudar, iOS tetap transisi bawaan',
    (t) async {
      await t.pumpWidget(_app());
      await t.tap(find.byKey(const ValueKey('all')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final cupertino = find.ancestor(
        of: find.byType(_Detail),
        matching: find.byType(CupertinoPageTransition),
      );
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        expect(cupertino, findsOneWidget); // geser-kembali iOS tetap ada
      } else {
        expect(cupertino, findsNothing);
        expect(
          find.ancestor(
            of: find.byType(_Detail),
            matching: find.byType(FadeTransition),
          ),
          findsWidgets,
        );
      }
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
