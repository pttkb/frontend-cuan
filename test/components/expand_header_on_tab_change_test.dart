import 'package:cuan_app/components/expand_header_on_tab_change.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirip detail saham: header tinggi (harga + chart), strip tab tersemat,
/// tab 0 pendek (Ringkasan), tab 1 kosong (Key Statistics, halaman terpisah),
/// tab 2 panjang (Informasi Broker).
Widget _app(ScrollController outer, {bool reduce = false}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
    child: child!,
  ),
  home: DefaultTabController(
    length: 3,
    child: ExpandHeaderOnTabChange(
      outer: outer,
      ignore: const {1},
      child: Scaffold(
        body: NestedScrollView(
          controller: outer,
          headerSliverBuilder: (context, _) => [
            const SliverToBoxAdapter(
              child: SizedBox(height: 400, child: Text('HEADER')),
            ),
            const SliverPersistentHeader(pinned: true, delegate: _Tabs()),
          ],
          body: TabBarView(
            physics: const NeverScrollableScrollPhysics(),
            children: [
              ListView(
                children: [for (var i = 0; i < 3; i++) Text('ringkasan $i')],
              ),
              const SizedBox.shrink(),
              ListView(
                children: [
                  for (var i = 0; i < 60; i++)
                    SizedBox(height: 40, child: Text('broker $i')),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

class _Tabs extends SliverPersistentHeaderDelegate {
  const _Tabs();
  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      const Material(
        child: TabBar(
          tabs: [
            Tab(text: 'Ringkasan'),
            Tab(text: 'Key Statistics'),
            Tab(text: 'Informasi Broker'),
          ],
        ),
      );
  @override
  double get maxExtent => 48;
  @override
  double get minExtent => 48;
  @override
  bool shouldRebuild(covariant _Tabs old) => false;
}

/// Buka tab Broker lalu gulir sampai header terlipat.
Future<void> _scrollBroker(WidgetTester t) async {
  await t.tap(find.text('Informasi Broker'));
  await t.pumpAndSettle();
  await t.drag(find.text('broker 2'), const Offset(0, -600));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('gulir Broker lalu pindah ke Ringkasan: header muncul lagi', (
    t,
  ) async {
    final outer = ScrollController();
    addTearDown(outer.dispose);
    await t.pumpWidget(_app(outer));
    await _scrollBroker(t);
    final folded = outer.offset;
    expect(folded, greaterThan(300)); // header terlipat

    await t.tap(find.text('Ringkasan'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    // Sedang turun kembali, bukan meloncat.
    expect(outer.offset, inExclusiveRange(0, folded));

    await t.pumpAndSettle();
    expect(outer.offset, 0);
    expect(find.text('HEADER'), findsOneWidget);
    expect(find.text('ringkasan 0'), findsOneWidget);
  });

  testWidgets('tab yang diabaikan (Key Statistics) tidak menggeser header', (
    t,
  ) async {
    final outer = ScrollController();
    addTearDown(outer.dispose);
    await t.pumpWidget(_app(outer));
    await _scrollBroker(t);
    final folded = outer.offset;

    await t.tap(find.text('Key Statistics'));
    await t.pumpAndSettle();
    expect(outer.offset, folded);
  });

  testWidgets('animasi HP dimatikan: header langsung muncul', (t) async {
    final outer = ScrollController();
    addTearDown(outer.dispose);
    await t.pumpWidget(_app(outer, reduce: true));
    await _scrollBroker(t);
    expect(outer.offset, greaterThan(0));

    await t.tap(find.text('Ringkasan'));
    await t.pump();
    expect(outer.offset, 0);
  });
}
