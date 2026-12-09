import 'package:cuan_app/components/watchlist_empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Watchlist kosong: judul, petunjuk, dan tombol Cari saham',
      (WidgetTester tester) async {
    int searched = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: WatchlistEmptyState(onSearch: () => searched++)),
    ));
    expect(find.text('Watchlist masih kosong'), findsOneWidget);
    expect(find.text('Tekan bintang di halaman saham untuk menambahkannya.'),
        findsOneWidget);
    await tester.tap(find.text('Cari saham'));
    expect(searched, 1);
  });

  testWidgets('bisa dipasang di dalam ListView (tinggi tak terbatas)',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: <Widget>[WatchlistEmptyState(onSearch: () {})]),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('Cari saham'), findsOneWidget);
  });
}
