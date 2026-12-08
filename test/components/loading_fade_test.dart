import 'package:cuan_app/components/loading_fade.dart';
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

void main() {
  var builds = 0;
  Widget app(bool loading, {bool reduce = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduce),
      child: Scaffold(
        body: LoadingFade(
          loading: loading,
          skeleton: const Text('SKELETON'),
          content: (_) {
            builds++;
            return const Text('KONTEN');
          },
        ),
      ),
    ),
  );

  setUp(() => builds = 0);

  testWidgets('data siap: skeleton memudar silang ke konten', (t) async {
    await t.pumpWidget(app(true));
    expect(builds, 0); // konten belum dibangun selama memuat
    expect(find.text('KONTEN'), findsNothing);

    await t.pumpWidget(app(false));
    await t.pump(const Duration(milliseconds: 130));
    expect(_visible(t, find.text('SKELETON')), inExclusiveRange(0, 1));
    expect(_visible(t, find.text('KONTEN')), inExclusiveRange(0, 1));

    await t.pumpAndSettle();
    expect(find.text('SKELETON'), findsNothing);
    expect(_visible(t, find.text('KONTEN')), 1);
  });

  testWidgets('animasi HP dimatikan: langsung berganti', (t) async {
    await t.pumpWidget(app(true, reduce: true));
    await t.pumpWidget(app(false, reduce: true));
    await t.pump();
    expect(find.text('SKELETON'), findsNothing);
    expect(_visible(t, find.text('KONTEN')), 1);
  });
}
