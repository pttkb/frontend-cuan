import 'package:cuan_app/components/keep_alive_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirip detail saham: header tinggi (harga + chart), strip tab tersemat,
/// tab 0 pendek (Ringkasan) dan tab 1 panjang (Key Statistics), keduanya
/// keep-alive.
Widget _app(ScrollController outer) => MaterialApp(
  home: DefaultTabController(
    length: 2,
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
            KeepAliveTab(
              index: 0,
              child: ListView(
                children: [for (var i = 0; i < 3; i++) Text('ringkasan $i')],
              ),
            ),
            KeepAliveTab(
              index: 1,
              child: ListView(
                children: [
                  for (var i = 0; i < 80; i++)
                    SizedBox(height: 40, child: Text('ks $i')),
                ],
              ),
            ),
          ],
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

void main() {
  testWidgets('gulir ke atas dari tengah: header tidak langsung ikut turun', (
    t,
  ) async {
    final outer = ScrollController();
    addTearDown(outer.dispose);
    await t.pumpWidget(_app(outer));
    // Ringkasan sudah pernah tampil (tetap hidup di belakang), lalu pindah.
    await t.tap(find.text('Key Statistics'));
    await t.pumpAndSettle();

    await t.drag(find.text('ks 3'), const Offset(0, -1500));
    await t.pumpAndSettle();
    final folded = outer.offset;
    expect(folded, outer.position.maxScrollExtent); // header terlipat penuh

    // Gulir ke atas sedikit: isi yang bergerak, header tetap terlipat.
    await t.drag(find.byType(ListView).last, const Offset(0, 200));
    await t.pumpAndSettle();
    expect(outer.offset, folded);
    expect(find.text('HEADER'), findsNothing);
  });

  testWidgets('pindah tab lalu kembali: isi tab tidak dibuat ulang', (t) async {
    final outer = ScrollController();
    addTearDown(outer.dispose);
    await t.pumpWidget(_app(outer));
    final before = t.state(find.byType(KeepAliveTab).first);

    await t.tap(find.text('Key Statistics'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ringkasan'));
    await t.pumpAndSettle();

    expect(t.state(find.byType(KeepAliveTab).first), same(before));
  });
}
