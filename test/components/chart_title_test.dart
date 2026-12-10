import 'package:cuan_app/components/chart_title.dart';
import 'package:cuan_app/controllers/chart_data_source.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/providers/stock_detail_provider.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_web_socket.dart';

class _NoStocks implements StocksService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoAuth implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Judul chart layar penuh (halamannya sendiri memuat WebView, jadi tidak bisa dites di sini).
void main() {
  Future<void> host(WidgetTester t, ChartDataSource<ChangeNotifier> source, {double textScale = 1}) =>
      t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            appBar: AppBar(title: ChartTitle(source: source)),
          ),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      );

  testWidgets('IHSG: simbol saja sampai ada data, lalu ikut status koneksi', (t) async {
    final FakeConnector connect = FakeConnector();
    final StocksProvider stocks = StocksProvider(
      _NoStocks(),
      _NoAuth(),
      openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
    );
    stocks.setIhsgLive(true);
    await host(t, IhsgChartDataSource(stocks));
    expect(find.text('IHSG'), findsOneWidget);
    expect(find.byType(Text), findsOneWidget);

    connect.last.accept();
    connect.last.serverSend('{"type":"ihsg_tick","data":{"last":5288,"data_date":"2026-12-08"}}');
    await t.pump();
    await t.pump();
    expect(find.textContaining('data Sel, 8 Des'), findsOneWidget);

    connect.last.serverClose();
    await t.pump();
    await t.pump(const Duration(seconds: 5));
    expect(find.text('Menyambung ulang…'), findsOneWidget);
    await t.pump(const Duration(seconds: 25));
    expect(find.text('Data terakhir Sel, 8 Des'), findsOneWidget);
    expect(find.byIcon(Icons.sync_problem), findsOneWidget);

    stocks.dispose();
  });

  testWidgets('saham: label dari harga live saham itu', (t) async {
    final FakeConnector connect = FakeConnector();
    final StockDetailProvider detail = StockDetailProvider(
      _NoStocks(),
      openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
    );
    detail.startLive(wsBaseUrl: 'ws://tes', symbol: 'BBCA', owner: 'tes');
    await host(t, StockChartDataSource(detail, 'BBCA'));
    connect.last.accept();
    connect.last.serverSend('{"type":"tick","data":{"BBCA":{"last":6000,"date":"2026-12-08"}}}');
    await t.pump();
    await t.pump();
    expect(find.text('BBCA'), findsOneWidget);
    expect(find.textContaining('data Sel, 8 Des'), findsOneWidget);

    connect.last.serverClose();
    await t.pump();
    await t.pump(const Duration(seconds: 31));
    expect(find.text('Data terakhir Sel, 8 Des'), findsOneWidget);

    detail.dispose();
  });

  testWidgets('muat di AppBar walau huruf HP diperbesar', (t) async {
    t.view.physicalSize = const Size(720, 1280);
    t.view.devicePixelRatio = 2; // lebar 360
    addTearDown(t.view.reset);
    final FakeConnector connect = FakeConnector();
    final StocksProvider stocks = StocksProvider(
      _NoStocks(),
      _NoAuth(),
      openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
    );
    stocks.setIhsgLive(true);
    await host(t, IhsgChartDataSource(stocks), textScale: 2);
    connect.last.accept();
    connect.last.serverSend('{"type":"ihsg_tick","data":{"last":5288,"data_date":"2026-12-08"}}');
    await t.pump();
    await t.pump();
    final Rect bar = t.getRect(find.byType(AppBar));
    for (final Finder text in <Finder>[find.text('IHSG'), find.textContaining('data Sel, 8 Des')]) {
      final Rect box = t.getRect(text);
      expect(bar.expandToInclude(box), bar, reason: 'keluar dari AppBar: $box');
    }

    stocks.dispose();
  });
}
