import 'dart:async';

import 'package:cuan_app/components/chart_veil.dart';
import 'package:cuan_app/controllers/chart_data_source.dart';
import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/home_page.dart' show Ohlc;
import 'package:cuan_app/pages/screen/tradingview_chart_page.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_web_socket.dart';
import '../support/fake_web_view.dart';

/// Chart IHSG palsu: candle harian ditutup di 7.001, candle 15 menit di 7.015.
class _FakeStocks implements StocksService {
  bool down = false;

  /// Diisi: jawaban menggantung sampai ini selesai.
  Completer<void>? hold;

  final List<String> requests = <String>[];

  @override
  Future<ChartPayload> getIhsgChartWithIndicators({
    String interval = '1d',
    int limit = 60,
  }) async {
    requests.add(interval);
    final bool fail = down;
    await hold?.future;
    if (fail) throw Exception('offline');
    final double close = interval == '1d' ? 7001 : 7015;
    return ChartPayload(
      candles: <Ohlc>[
        Ohlc(
          time: DateTime.utc(2026, 12, 10, 3),
          open: 7000,
          high: 7020,
          low: 6990,
          close: close,
          volume: 1,
        ),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoAuth implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester t, [Duration duration = const Duration(seconds: 1)]) async {
  const Duration step = Duration(milliseconds: 50);
  for (Duration e = Duration.zero; e < duration; e += step) {
    await t.pump(step);
  }
}

/// Chart layar penuh IHSG, dibuka di timeframe harian.
class _Env {
  final FakeConnector connect = FakeConnector();
  final _FakeStocks api = _FakeStocks();
  late final StocksProvider stocks = StocksProvider(
    api,
    _NoAuth(),
    openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
  );

  Future<void> start(WidgetTester t) async {
    // Cukup tinggi untuk semua timeframe di sheet, cukup lebar untuk baris OHLC (huruf tes lebar).
    t.view.physicalSize = const Size(1500, 3600);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    stocks.setIhsgLive(true);
    await open(t);
    expect(find.text('C 7001.00'), findsOneWidget);
  }

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: TradingViewChartPage(source: IhsgChartDataSource(stocks)),
      ),
    );
    await _frames(t);
  }

  /// Harga live IHSG 7.009 pada 10 Des 2026 pukul [time] WIB.
  void tick(String time) => connect.last
    ..accept()
    ..serverSend(
      '{"type":"ihsg_tick","data":{"last":7009,"change_point":9,"change_pct":0.13,'
      '"data_date":"2026-12-10","as_of":"2026-12-10T$time:00+07:00"}}',
    );

  Future<void> pick(WidgetTester t, String timeframe) async {
    await t.tap(find.byTooltip('Timeframe'));
    await _frames(t);
    await t.tap(find.text(timeframe));
  }

  Future<void> stop(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    stocks.dispose();
    await t.pump(const Duration(seconds: 30));
  }
}

/// Seberapa tertutup chart-nya: 0 = terlihat penuh, 1 = tidak terlihat.
double _veil(WidgetTester t) {
  final Finder box = find.descendant(
    of: find.byType(ChartVeil),
    matching: find.byType(ColoredBox),
  );
  return box.evaluate().isEmpty ? 0 : t.widget<ColoredBox>(box).color.a;
}

void main() {
  late FakeWebViewPlatform web;
  setUp(() => InAppWebViewPlatform.instance = web = FakeWebViewPlatform());

  /// Harga penutupan terakhir yang dikirim ke chart.
  double drawnClose() =>
      double.parse(RegExp(r'"close":([\d.]+)').allMatches(web.scripts.join()).last[1]!);

  testWidgets('ganti timeframe: chart lama meredup, lalu yang baru muncul perlahan', (t) async {
    final _Env env = _Env();
    await env.start(t);
    expect(_veil(t), 0);

    env.api.hold = Completer<void>();
    await env.pick(t, '15 minutes');
    await _frames(t);
    expect(find.text('15m'), findsOneWidget);
    expect(find.text('C 7001.00'), findsOneWidget, reason: 'candle harian masih tampil');
    expect(_veil(t), closeTo(.55, .01));

    env.api.hold!.complete();
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(find.text('C 7015.00'), findsOneWidget);
    expect(_veil(t), greaterThan(.9), reason: 'mulai tertutup');
    await _frames(t);
    expect(_veil(t), 0);
    expect(drawnClose(), 7015);

    await env.stop(t);
  });

  testWidgets('selama timeframe baru dimuat, harga live tetap di candle yang tampil', (t) async {
    final _Env env = _Env();
    await env.start(t);
    env.tick('11:00');
    await _frames(t);
    expect(find.text('C 7009.00'), findsOneWidget, reason: 'candle harian 10 Des ikut harga live');

    env.api.hold = Completer<void>();
    await env.pick(t, '15 minutes');
    await _frames(t);
    expect(find.text('C 7009.00'), findsOneWidget);

    env.api.hold!.complete();
    await _frames(t);
    expect(find.text('C 7015.00'), findsOneWidget, reason: 'candle 10:00-10:15 sudah tutup');

    await env.stop(t);
  });

  testWidgets('harga live sampai ke chart, juga sesudah ganti timeframe', (t) async {
    final _Env env = _Env();
    await env.start(t);
    expect(drawnClose(), 7001);
    env.tick('10:10'); // milik candle harian 10 Des dan candle 10:00-10:15
    await _frames(t);
    expect(drawnClose(), 7009);

    env.api.hold = Completer<void>();
    await env.pick(t, '15 minutes');
    await _frames(t);
    env.api.hold!.complete();
    await _frames(t);
    expect(find.text('C 7009.00'), findsOneWidget);
    expect(drawnClose(), 7009);

    await env.pick(t, '1 day');
    await _frames(t);
    expect(drawnClose(), 7009, reason: 'timeframe dari cache');

    await t.pumpWidget(const SizedBox());
    web.scripts.clear();
    await env.open(t);
    expect(drawnClose(), 7009, reason: 'halaman dibuka lagi');

    await env.stop(t);
  });

  testWidgets('kembali ke timeframe yang sudah dimuat: tanpa permintaan baru, tetap beranimasi', (t) async {
    final _Env env = _Env();
    await env.start(t);
    await env.pick(t, '15 minutes');
    await _frames(t);
    expect(env.api.requests, <String>['1d', '15m']);

    await env.pick(t, '1 day');
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(find.text('C 7001.00'), findsOneWidget);
    expect(_veil(t), greaterThan(.9));
    await _frames(t);
    expect(_veil(t), 0);
    expect(env.api.requests, <String>['1d', '15m']);

    await env.stop(t);
  });

  testWidgets('timeframe gagal dimuat: chart bilang gagal, bukan candle timeframe lama', (t) async {
    final _Env env = _Env();
    await env.start(t);

    env.api.down = true;
    await env.pick(t, '15 minutes');
    await _frames(t);
    expect(find.text('15m'), findsOneWidget);
    expect(find.text('Chart gagal dimuat'), findsOneWidget);
    expect(find.text('C 7001.00'), findsNothing);
    expect(web.scripts.last, contains('setData([])'));

    env.api.down = false;
    await t.tap(find.text('Coba lagi'));
    await _frames(t);
    expect(find.text('C 7015.00'), findsOneWidget);
    expect(find.text('Chart gagal dimuat'), findsNothing);

    await env.stop(t);
  });

  testWidgets('gagal karena putus: dimuat sendiri begitu tersambung lagi', (t) async {
    final _Env env = _Env();
    await env.start(t);
    env.connect.last.accept();
    await _frames(t);
    env.connect.last.serverClose();
    env.api.down = true;
    await env.pick(t, '15 minutes');
    await _frames(t);
    expect(find.text('Chart gagal dimuat'), findsOneWidget);

    env.api.down = false;
    while (env.connect.sockets.length < 2) {
      await t.pump(const Duration(seconds: 1));
    }
    env.connect.last.accept();
    await _frames(t);
    expect(find.text('C 7015.00'), findsOneWidget);

    await env.stop(t);
  });

  testWidgets('server menolak terus: dicoba sendiri sekali saja', (t) async {
    final _Env env = _Env();
    await env.start(t);
    env.connect.last.accept();
    await _frames(t);

    env.api.down = true;
    await env.pick(t, '15 minutes');
    await _frames(t, const Duration(seconds: 10));
    expect(env.api.requests, <String>['1d', '15m', '15m']);
    expect(find.text('Chart gagal dimuat'), findsOneWidget);

    await env.stop(t);
  });
}
