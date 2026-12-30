import 'dart:io';

import 'package:cuan_app/components/bottom_navigation_item.dart';
import 'package:cuan_app/components/lazy_tab_stack.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Huruf yang tampil di HP Android: Roboto, karena "Inter" di tema tidak ikut
/// dibundel. Huruf bawaan tes berbentuk kotak dan jauh lebih lebar.
Future<void> _loadPhoneFont() async {
  // <flutter>/bin/cache/artifacts/engine/<platform>/flutter_tester
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  final roboto = RegExp(r'roboto-(regular|medium|bold)\.ttf$', caseSensitive: false);
  final font = FontLoader('Inter');
  for (final f in Directory('${artifacts.path}/material_fonts').listSync()) {
    if (f is! File || !roboto.hasMatch(f.path)) continue;
    font.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  await font.load();
}

/// Opasitas efektif [f]: hasil kali semua lapisan pudar di atasnya.
double _visible(WidgetTester t, Finder f) {
  var v = 1.0;
  for (final w in t.widgetList<FadeTransition>(
    find.ancestor(of: f, matching: find.byType(FadeTransition)),
  )) {
    v *= w.opacity.value;
  }
  return v;
}

/// Halaman tab yang mencatat berapa kali dibuat dan status [TabActive].
class _Page extends StatefulWidget {
  const _Page(this.name, this.log);
  final String name;
  final List<String> log;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    widget.log.add('init ${widget.name}');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.log.add('${widget.name} active=${TabActive.of(context)}');
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      for (var i = 0; i < 60; i++)
        SizedBox(height: 40, child: Text('${widget.name} $i')),
    ],
  );
}

/// Mirip MainPage: menu bawah + LazyTabStack + PopScope.
class _Shell extends StatefulWidget {
  const _Shell(this.log);
  final List<String> log;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int index = 0;
  void select(int i) => setState(() => index = i);

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: index == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) select(0);
    },
    child: Scaffold(
      body: LazyTabStack(
        index: index,
        children: [
          _Page('HOME', widget.log),
          _Page('MARKET', widget.log),
          _Page('MODUL', widget.log),
        ],
      ),
      bottomNavigationBar: CuanNavigationBar(
        items: const [
          NavItem(icon: Icons.home_outlined, label: 'Home'),
          NavItem(icon: Icons.show_chart, label: 'Market'),
          NavItem(icon: Icons.school, label: 'Modul'),
        ],
        currentIndex: index,
        onTap: select,
      ),
    ),
  );
}

Widget _app(List<String> log, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: _Shell(log),
  ),
);

void main() {
  testWidgets('tab dibangun saat pertama dibuka, lalu tidak dibuat ulang', (
    t,
  ) async {
    final log = <String>[];
    await t.pumpWidget(_app(log));
    expect(log.where((e) => e.startsWith('init')), ['init HOME']);

    await t.tap(find.text('Market'));
    await t.pumpAndSettle();
    await t.tap(find.text('Home'));
    await t.pumpAndSettle();
    await t.tap(find.text('Market'));
    await t.pumpAndSettle();

    expect(log.where((e) => e.startsWith('init')), [
      'init HOME',
      'init MARKET',
    ]);
  });

  testWidgets('posisi scroll tetap setelah pindah tab', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(log));
    await t.drag(find.text('HOME 2'), const Offset(0, -600));
    await t.pumpAndSettle();
    expect(find.text('HOME 0'), findsNothing);

    await t.tap(find.text('Market'));
    await t.pumpAndSettle();
    await t.tap(find.text('Home'));
    await t.pumpAndSettle();
    expect(find.text('HOME 0'), findsNothing); // tidak kembali ke atas
  });

  testWidgets('TabActive memberi tahu halaman saat tab-nya disembunyikan', (
    t,
  ) async {
    final log = <String>[];
    await t.pumpWidget(_app(log));
    await t.tap(find.text('Market'));
    await t.pumpAndSettle();
    expect(log, contains('HOME active=false'));
    await t.tap(find.text('Home'));
    await t.pumpAndSettle();
    expect(log.lastWhere((e) => e.startsWith('HOME ')), 'HOME active=true');
  });

  testWidgets('fade-through: lama pudar dulu, baru masuk', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(log));
    await t.tap(find.text('Market'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(_visible(t, find.text('HOME 0')), inExclusiveRange(0, 1));
    expect(_visible(t, find.text('MARKET 0')), 0);

    await t.pump(const Duration(milliseconds: 150));
    expect(_visible(t, find.text('MARKET 0')), inExclusiveRange(0, 1));

    await t.pumpAndSettle();
    expect(find.text('HOME 0'), findsNothing); // disembunyikan (Offstage)
    expect(_visible(t, find.text('MARKET 0')), 1);
  });

  testWidgets('animasi HP dimatikan: langsung berganti', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(log, reduce: true));
    await t.tap(find.text('Market'));
    await t.pump();
    expect(find.text('HOME 0'), findsNothing);
    expect(_visible(t, find.text('MARKET 0')), 1);
  });

  testWidgets('tab tersembunyi tidak bisa disentuh', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(log));
    await t.tap(find.text('Market'));
    await t.pumpAndSettle();
    expect(find.text('HOME 0', skipOffstage: false), findsOneWidget);
    expect(find.text('HOME 0'), findsNothing);
  });

  testWidgets('Back di tab lain kembali ke Home, di Home keluar', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(log));
    await t.tap(find.text('Modul'));
    await t.pumpAndSettle();
    expect(find.text('MODUL 0'), findsOneWidget);

    final handled = await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(handled, isTrue); // ditahan PopScope
    expect(find.text('HOME 0'), findsOneWidget);
    expect(find.text('MODUL 0'), findsNothing);
  });

  group('label menu bawah, 6 menu, huruf HP 2×', () {
    setUpAll(_loadPhoneFont);

    for (final (width, home, community) in [
      (320.0, 12.0, 9.5),
      (360.0, 12.0, 10.8),
      (412.0, 12.0, 12.0),
      (600.0, 13.8, 13.8),
    ]) {
      testWidgets('layar $width dp: satu baris, hanya yang tidak muat yang '
          'mengecil', (t) async {
        t.view.physicalSize = Size(width, 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        Future<void> show(int selected) => t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 800),
                textScaler: const TextScaler.linear(2),
              ),
              child: Scaffold(
                bottomNavigationBar: CuanNavigationBar(
                  items: const [
                    NavItem(icon: Icons.home, label: 'Home'),
                    NavItem(icon: Icons.show_chart, label: 'Market'),
                    NavItem(icon: Icons.school, label: 'Modul'),
                    NavItem(icon: Icons.science, label: 'Journal'),
                    NavItem(icon: Icons.newspaper, label: 'News'),
                    NavItem(icon: Icons.people, label: 'Community'),
                  ],
                  currentIndex: selected,
                  onTap: (_) {},
                ),
              ),
            ),
          ),
        );
        double size(String label) {
          final text = find.text(label);
          final para = t.renderObject<RenderParagraph>(text);
          expect(
            para.getMaxIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(width / 6 - 3.9),
            reason: '$label tidak muat di slotnya',
          );
          return MediaQuery.textScalerOf(
            t.element(text),
          ).scale(para.text.style!.fontSize!);
        }

        for (final selected in [0, 5]) {
          await show(selected); // yang dipilih hurufnya tebal
          await t.pumpAndSettle();
          for (final label in ['Home', 'Market', 'Modul', 'Journal', 'News']) {
            expect(size(label), closeTo(home, .01), reason: label);
          }
          expect(size('Community'), closeTo(community, .1));
        }
      });
    }
  });
}
