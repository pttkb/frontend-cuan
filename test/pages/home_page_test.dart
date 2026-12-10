import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/home_page.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../support/fake_web_socket.dart';

Ohlc _bar(DateTime time) =>
    Ohlc(time: time, open: 7000, high: 7010, low: 6990, close: 7005, volume: 1);

/// Backend palsu: IHSG menit 10 Des 2026 pukul 09:00-11:59 WIB, harian 4-10 Des 2026.
class _FakeStocks implements StocksService {
  @override
  Future<ChartPayload> getIhsgChartWithIndicators({
    String interval = '1d',
    int limit = 60,
  }) async => ChartPayload(
    candles: interval == '1m'
        ? <Ohlc>[for (int i = 0; i < 180; i++) _bar(DateTime.utc(2026, 12, 10, 2, i))]
        : <Ohlc>[for (final int day in <int>[4, 7, 8, 9, 10]) _bar(DateTime.utc(2026, 12, day))],
  );

  @override
  Future<List<StockListItem>> list({String? filter, int limit = 10}) async => <StockListItem>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoAuth implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester t) async {
  for (int i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Tulisan di sumbu bawah chart IHSG (digambar di kanvas, jadi tidak bisa dicari dengan find.text).
List<String> _axisLabels(WidgetTester t) {
  final dynamic axis = t.renderObject(find.byType(DateTimeCategoryAxis));
  return <String>[for (final dynamic label in axis.visibleLabels) label.text as String];
}

void main() {
  testWidgets('sumbu bawah chart IHSG: jam WIB di 1D, tanggal di rentang lain', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await initializeDateFormatting('id_ID');
    final FakeConnector connect = FakeConnector();
    final StocksProvider stocks = StocksProvider(
      _FakeStocks(),
      _NoAuth(),
      openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
    );
    await t.pumpWidget(
      ChangeNotifierProvider<StocksProvider>.value(
        value: stocks,
        child: MaterialApp(theme: AppTheme.light, home: const HomePage()),
      ),
    );
    await _frames(t);

    final List<String> hours = _axisLabels(t);
    expect(hours.length, greaterThan(1));
    expect(hours.first, '09:00');
    expect(hours, everyElement(matches(RegExp(r'^(09|10|11):\d\d$'))));

    await t.tap(find.text('1W'));
    await _frames(t);
    final List<String> days = _axisLabels(t);
    expect(days.first, '04 Dec');
    expect(days, everyElement(matches(RegExp(r'^\d\d Dec$'))));

    await t.pumpWidget(const SizedBox());
    stocks.dispose();
    await t.pump(const Duration(seconds: 30));
  });
}
