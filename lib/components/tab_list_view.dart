import 'package:flutter/widgets.dart';

/// Pengganti [ListView] untuk isi tab.
///
/// Kalau [nested] true, isi tab berada di dalam [NestedScrollView] yang
/// strip tab-nya dibungkus `SliverOverlapAbsorber`. Daftar lalu diawali
/// [SliverOverlapInjector] supaya bagian atasnya tidak tertutup strip tab
/// yang tersemat saat header (harga + chart) terlipat penuh.
class TabListView extends StatelessWidget {
  const TabListView({
    super.key,
    required this.children,
    this.nested = false,
    this.padding = EdgeInsets.zero,
    this.physics,
  });

  final List<Widget> children;
  final bool nested;
  final EdgeInsetsGeometry padding;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    if (!nested) {
      return ListView(physics: physics, padding: padding, children: children);
    }
    return CustomScrollView(
      physics: physics,
      slivers: [
        ...nestedTabInjector(context),
        SliverPadding(
          padding: padding,
          sliver: SliverList.list(children: children),
        ),
      ],
    );
  }
}

/// Sliver pembuka isi tab di dalam [NestedScrollView] (lihat [TabListView]).
List<Widget> nestedTabInjector(BuildContext context) => [
  SliverOverlapInjector(
    handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
  ),
];
