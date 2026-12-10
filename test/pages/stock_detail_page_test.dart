import 'package:cuan_app/components/price_change.dart';
import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/dividend_item.dart';
import 'package:cuan_app/data/model/key_stats_latest.dart';
import 'package:cuan_app/data/model/ratio_item.dart';
import 'package:cuan_app/data/model/stock_detail.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/market_search_page.dart';
import 'package:cuan_app/pages/screen/stock_detail_page.dart';
import 'package:cuan_app/providers/stock_detail_provider.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../support/fake_web_socket.dart';

/// Backend palsu: harga BBCA Rp 1.000 (penutupan sebelumnya 990), atau tidak terjangkau.
class _FakeStocks implements StocksService {
  bool down = false;

  /// Nama perusahaan dari backend; null = sama dengan kode sahamnya.
  String? companyName;

  /// Candle per timeframe ("1d", "5m"); yang tidak ada = chart kosong.
  Map<String, List<CandleItem>> candles = <String, List<CandleItem>>{};

  @override
  Future<StockDetail> getDetail(String ticker) async {
    if (down) throw Exception('offline');
    return StockDetail(
      ticker: ticker,
      companyName: companyName ?? ticker,
      lastPrice: 1000,
      prevClose: 990,
    );
  }

  @override
  Future<CandlePayload> getCandlePayload(String ticker,
      {String interval = '1d', int limit = 300}) async {
    if (down) throw Exception('offline');
    return CandlePayload(candles[interval] ?? const <CandleItem>[]);
  }

  @override
  Future<KeyStatsLatest> getKeyStatsLatest(String ticker, {String basis = 'TTM'}) =>
      Future<KeyStatsLatest>.error(Exception('404'));

  @override
  Future<List<DividendItem>> getDividends(String ticker, {int years = 6}) async =>
      <DividendItem>[];

  @override
  Future<List<RatioItem>> getRatios(String ticker, {String period = 'Q', int limit = 24}) async =>
      <RatioItem>[];

  @override
  Future<List<dynamic>> getEarningsMatrix(String ticker) async => <dynamic>[];

  @override
  Future<List<StockListItem>> list({String? filter, int limit = 10}) async => <StockListItem>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoAuth implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester t, Duration duration) async {
  const Duration step = Duration(milliseconds: 50);
  for (Duration e = Duration.zero; e < duration; e += step) {
    await t.pump(step);
  }
}

class _Env {
  final FakeConnector connect = FakeConnector();
  final _FakeStocks api = _FakeStocks();
  final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
  late final StockDetailProvider detail = StockDetailProvider(
    api,
    openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
  );
  late final StocksProvider stocks = StocksProvider(
    api,
    _NoAuth(),
    openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
  );

  Future<void> start(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await initializeDateFormatting('id_ID');
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StockDetailProvider>.value(value: detail),
          ChangeNotifierProvider<StocksProvider>.value(value: stocks),
        ],
        child: MaterialApp(
          navigatorKey: nav,
          theme: AppTheme.light,
          home: const Scaffold(body: Text('beranda')),
        ),
      ),
    );
  }

  /// Harga live. Tanpa [date] tidak ada label jam: yang diuji hanya harganya.
  void tick(num last, num change, num pct, {String? date}) => connect.last.serverSend(
    '{"type":"tick","data":{"BBCA":{"last":$last,"change_point":$change,"change_pct":$pct'
    '${date == null ? '' : ',"date":"$date"'}}}}',
  );

  /// Detail BBCA dari daftar yang menampilkan Rp 905, turun 15 (-1,63%).
  Route<void> bbca() => MaterialPageRoute<void>(
    builder: (_) => const StockDetailPage(
      ticker: 'BBCA',
      company: 'Bank Central Asia',
      price: 905,
      change: -15,
      changePct: -1.63,
    ),
  );

  void push() => nav.currentState!.push(bbca());

  /// Kunjungan pertama: tersambung, harga live Rp 1.010, lalu kembali ke daftar.
  Future<void> firstVisit(WidgetTester t) async {
    push();
    await _frames(t, const Duration(seconds: 1));
    connect.last.accept();
    tick(1010, 20, 2.02);
    await _frames(t, const Duration(seconds: 1));
    expect(find.text('1010'), findsOneWidget);
    nav.currentState!.pop();
    await _frames(t, const Duration(seconds: 1));
    expect(find.byType(StockDetailPage), findsNothing);
  }

  Future<void> stop(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    detail.dispose();
    stocks.dispose();
    await t.pump(const Duration(seconds: 30));
  }
}

PriceChange _change(WidgetTester t) => t.widget<PriceChange>(find.byType(PriceChange).first);

/// Candle dengan waktu seperti kiriman backend.
List<CandleItem> _candles(List<String> times) => <CandleItem>[
  for (final String ts in times)
    CandleItem.fromJson(<String, dynamic>{
      'ts': ts,
      'open': 1000,
      'high': 1010,
      'low': 990,
      'close': 1005,
      'volume': 100,
    }),
];

/// Tahan candle paling kanan sampai kotak infonya muncul.
Future<void> _holdLastCandle(WidgetTester t) async {
  final Rect chart = t.getRect(find.byType(SfCartesianChart));
  final TestGesture finger = await t.startGesture(chart.centerRight - const Offset(60, 0));
  await _frames(t, const Duration(seconds: 1));
  await finger.up();
  await t.pump();
}

void main() {
  testWidgets('dibuka ulang tanpa sinyal: harga dari daftar, lalu "Menyambung ulang…"', (t) async {
    final _Env env = _Env();
    await env.start(t);
    await env.firstVisit(t);

    env.api.down = true;
    env.push();
    for (int i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('1010'), findsNothing, reason: 'harga kunjungan lama, frame $i');
    }
    env.connect.last.failConnect();
    await _frames(t, const Duration(seconds: 6));
    expect(find.text('905'), findsOneWidget);
    expect(_change(t).change, -15);
    expect(_change(t).pct, -1.63);
    expect(find.text('Menyambung ulang…'), findsOneWidget);

    await env.stop(t);
  });

  testWidgets('dibuka ulang dengan sinyal: harga baru menggantikan harga dari daftar', (t) async {
    final _Env env = _Env();
    await env.start(t);
    await env.firstVisit(t);

    env.push();
    await _frames(t, const Duration(seconds: 1));
    expect(find.text('1000'), findsOneWidget);
    expect(_change(t).change, 10);
    env.connect.last.accept();
    env.tick(1020, 30, 3.03);
    await _frames(t, const Duration(seconds: 1));
    expect(find.text('1020'), findsOneWidget);
    expect(_change(t).change, 30);
    expect(find.text('Menyambung ulang…'), findsNothing);

    await env.stop(t);
  });

  testWidgets('pertama dibuka tanpa sinyal: perubahan harga ikut daftar, bukan nol', (t) async {
    final _Env env = _Env();
    await env.start(t);
    env.api.down = true;
    env.push();
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.failConnect();
    await _frames(t, const Duration(seconds: 6));
    expect(find.text('905'), findsOneWidget);
    expect(_change(t).change, -15);
    expect(find.text('Menyambung ulang…'), findsOneWidget);

    await env.stop(t);
  });

  testWidgets('putus lama: "Menyambung ulang…" berganti data terakhir', (t) async {
    final _Env env = _Env();
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.accept();
    env.tick(1010, 20, 2.02, date: '2026-12-08');
    await _frames(t, const Duration(seconds: 1));

    env.connect.last.serverClose();
    await _frames(t, const Duration(seconds: 6));
    expect(find.text('Menyambung ulang…'), findsOneWidget);
    await _frames(t, const Duration(seconds: 25));
    expect(find.text('Data terakhir Sel, 8 Des'), findsOneWidget);
    expect(find.byIcon(Icons.sync_problem), findsOneWidget);
    expect(find.text('1010'), findsOneWidget, reason: 'harganya tidak dikosongkan');

    await env.stop(t);
  });

  testWidgets('label jam yang panjang tidak mempersempit nama perusahaan', (t) async {
    final _Env env = _Env();
    env.api.companyName = 'Bank Central Asia';
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.accept();
    env.tick(1010, 20, 2.02); // belum ada label
    await _frames(t, const Duration(seconds: 1));
    final double width = t.getSize(find.text('Bank Central Asia')).width;

    env.tick(1010, 20, 2.02, date: '2026-12-08');
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.serverClose();
    await _frames(t, const Duration(seconds: 31));
    expect(find.text('Data terakhir Sel, 8 Des'), findsOneWidget);
    expect(t.getSize(find.text('Bank Central Asia')).width, width);

    await env.stop(t);
  });

  testWidgets('saham yang sama dicari dari halamannya sendiri: harga tetap jalan', (t) async {
    final _Env env = _Env();
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.accept();
    env.tick(1010, 20, 2.02);
    await _frames(t, const Duration(seconds: 1));

    // Halaman lama baru dibuang sesudah halaman baru selesai masuk.
    pushStockFromSearch(env.nav.currentContext!, env.bbca(), backToHome: true);
    await _frames(t, const Duration(seconds: 1));
    expect(find.byType(StockDetailPage, skipOffstage: false), findsOneWidget);
    expect(env.connect.last.closedByClient, isFalse, reason: 'koneksi dipakai halaman baru');
    env.tick(1020, 30, 3.03);
    await _frames(t, const Duration(seconds: 1));
    expect(find.text('1020'), findsOneWidget);

    env.nav.currentState!.pop();
    await _frames(t, const Duration(seconds: 1));
    expect(env.connect.last.closedByClient, isTrue, reason: 'tidak ada lagi halaman detail');

    await env.stop(t);
  });

  // Candle harian dikirim tanpa zona (tanggal bursa), candle menit dengan zona WIB.
  testWidgets('kotak info chart: tanggal bursa di candle harian, jam WIB di candle menit', (t) async {
    final _Env env = _Env();
    env.api.candles = <String, List<CandleItem>>{
      '1d': _candles(<String>['2026-12-07T00:00:00', '2026-12-08T00:00:00', '2026-12-09T00:00:00']),
      '5m': _candles(<String>[
        '2026-12-09T09:35:00+07:00',
        '2026-12-09T09:40:00+07:00',
        '2026-12-09T09:45:00+07:00',
      ]),
    };
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));

    await _holdLastCandle(t);
    expect(find.text('09 Dec 2026'), findsOneWidget);

    await t.tap(find.text('5m'));
    await _frames(t, const Duration(seconds: 1));
    await _holdLastCandle(t);
    expect(find.text('09 Dec 2026, 09:45'), findsOneWidget);

    await env.stop(t);
  });
}
