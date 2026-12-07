import 'package:cuan_app/components/chart_status_view.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Semua skeleton harus bisa dirender di layar HP (390x844) tanpa error layout,
/// di tema terang dan gelap.
final _skeletons = <String, Widget>{
  'StockDetailSkeleton': const StockDetailSkeleton(),
  'ChartSkeleton': const ChartSkeleton(),
  'ChartStatusView loading': const ChartStatusView(loading: true),
  'SkeletonList saham': const SkeletonList(item: StockRowSkeleton()),
  'SkeletonList tanpa gambar': const SkeletonList(
    item: ListTileSkeleton(showLeading: false),
  ),
  'SkeletonList video': const SkeletonList(
    item: ListTileSkeleton(circle: false, leadingWidth: 112, leadingHeight: 63),
  ),
  'ArticleSkeleton': const ArticleSkeleton(image: true),
  'PosterSectionsSkeleton modul': const PosterSectionsSkeleton(
    hero: true,
    posterHeight: 280,
  ),
  'PosterSectionsSkeleton journal': const PosterSectionsSkeleton(
    searchBar: true,
  ),
  'PosterGridSkeleton': const PosterGridSkeleton(),
  'VideoDetailSkeleton': const VideoDetailSkeleton(),
  'ProfileSkeleton': const ProfileSkeleton(),
  'ChatSkeleton': const ChatSkeleton(),
};

Widget _app(Widget child, Brightness b, {bool noAnim = false}) => MaterialApp(
  theme: ThemeData(brightness: b),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: noAnim),
      child: Scaffold(body: child),
    ),
  ),
);

void main() {
  for (final e in _skeletons.entries) {
    for (final b in Brightness.values) {
      testWidgets('${e.key} (${b.name}) tanpa error layout', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(_app(e.value, b));
        await tester.pump(const Duration(milliseconds: 700));
        expect(tester.takeException(), isNull);
        expect(find.byType(Shimmer), findsWidgets);
      });
    }
  }

  testWidgets('Shimmer diam kalau animasi HP dimatikan', (tester) async {
    await tester.pumpWidget(
      _app(const ChartSkeleton(), Brightness.light, noAnim: true),
    );
    // Ticker yang berjalan mendaftarkan transient callback tiap frame.
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('Shimmer beranimasi kalau animasi HP aktif', (tester) async {
    await tester.pumpWidget(_app(const ChartSkeleton(), Brightness.light));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
  });
}
