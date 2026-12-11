import 'dart:async';
import 'dart:math' as math;

import 'package:cuan_app/components/chip_segment_row.dart';
import 'package:cuan_app/components/freshness_label.dart';
import 'package:cuan_app/components/price_change.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/broker_summary_row.dart';
import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/dividend_item.dart';
import 'package:cuan_app/data/model/foreign_flow.dart';
import 'package:cuan_app/data/model/key_stats_latest.dart';
import 'package:cuan_app/data/model/ratio_item.dart';
import 'package:cuan_app/data/model/stock_detail.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/market_search_page.dart';
import 'package:cuan_app/pages/screen/stock_detail_page.dart';
import 'package:cuan_app/pages/screen/tradingview_chart_page.dart';
import 'package:cuan_app/providers/stock_detail_provider.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:cuan_app/utils/price_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../support/fake_web_socket.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../support/fake_web_view.dart';

/// Backend palsu: harga BBCA Rp 1.000 (penutupan sebelumnya 990), atau tidak terjangkau.
class _FakeStocks implements StocksService {
  bool down = false;

  /// Nama perusahaan dari backend; null = sama dengan kode sahamnya.
  String? companyName;

  /// Candle per timeframe ("1d", "5m"); yang tidak ada = chart kosong.
  Map<String, List<CandleItem>> candles = <String, List<CandleItem>>{};

  /// Diisi: jawaban menggantung sampai ini selesai. Gagal atau tidaknya ikut [down] saat diminta.
  Completer<void>? hold;

  /// Saham yang diminta, berurutan.
  final List<String> detailRequests = <String>[];

  /// Timeframe yang diminta, berurutan.
  final List<String> candleRequests = <String>[];

  /// Berapa kali daftar broker diminta.
  int brokerListRequests = 0;

  /// Ringkasan broker dijawab kosong.
  bool noBrokerRows = false;

  /// Berapa kali seri Foreign Flow diminta.
  int foreignFlowRequests = 0;

  Future<void> _answer() async {
    final bool fail = down;
    await hold?.future;
    if (fail) throw Exception('offline');
  }

  @override
  Future<StockDetail> getDetail(String ticker) async {
    detailRequests.add(ticker);
    await _answer();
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
    candleRequests.add(interval);
    await _answer();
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
  Future<List<BrokerSummaryRow>> fetchBrokerSummary(
    String ticker, {
    DateTime? tradeDate,
    String investor = 'all',
    String brokerType = 'all',
    bool net = false,
    int limit = 300,
  }) async {
    await _answer();
    if (noBrokerRows) return <BrokerSummaryRow>[];
    return <BrokerSummaryRow>[
      BrokerSummaryRow(
        tradeDate: DateTime(2026, 12, 9),
        buyerCode: 'YP',
        sellerCode: 'BK',
        bVal: 1000,
        bLot: 10,
        bAvg: 100,
        sVal: 900,
        sLot: 9,
        sAvg: 99,
      ),
    ];
  }

  @override
  Future<ForeignFlowSeries> fetchForeignFlow(String ticker) {
    foreignFlowRequests++;
    return Completer<ForeignFlowSeries>().future;
  }

  @override
  Future<List<Map<String, dynamic>>> listBrokers({
    String? category,
    String? q,
    int limit = 500,
    int offset = 0,
  }) async {
    brokerListRequests++;
    await _answer();
    return <Map<String, dynamic>>[
      <String, dynamic>{'code': 'YP', 'category': 'local'},
    ];
  }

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

  /// Rute bernama yang dibuka dari halaman, berurutan.
  final List<RouteSettings> named = <RouteSettings>[];
  late final StockDetailProvider detail = StockDetailProvider(
    api,
    openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
  );
  late final StocksProvider stocks = StocksProvider(
    api,
    _NoAuth(),
    openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
  );

  Future<void> start(WidgetTester t, {ThemeData? theme}) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await initializeDateFormatting('id_ID');
    await t.pumpWidget(
      MultiProvider(
        providers: [
          Provider<StocksService>.value(value: api),
          ChangeNotifierProvider<StockDetailProvider>.value(value: detail),
          ChangeNotifierProvider<StocksProvider>.value(value: stocks),
        ],
        child: MaterialApp(
          navigatorKey: nav,
          theme: theme ?? AppTheme.light,
          home: const Scaffold(body: Text('beranda')),
          onGenerateRoute: (RouteSettings settings) {
            named.add(settings);
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('halaman lain')),
            );
          },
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
  Route<void> bbca() => stock('BBCA', 'Bank Central Asia');

  Route<void> stock(String ticker, String company) => MaterialPageRoute<void>(
    builder: (_) => StockDetailPage(
      ticker: ticker,
      company: company,
      price: 905,
      change: -15,
      changePct: -1.63,
    ),
  );

  void push() => nav.currentState!.push(bbca());

  /// Detail BBCA dibuka selagi backend dan harga live tidak terjangkau.
  Future<void> openOffline(WidgetTester t) async {
    api
      ..down = true
      ..candles = <String, List<CandleItem>>{
        '1d': _candles(<String>['2026-12-08T00:00:00', '2026-12-09T00:00:00']),
        '5m': _candles(<String>['2026-12-09T09:40:00+07:00', '2026-12-09T09:45:00+07:00']),
      };
    await start(t);
    push();
    await _frames(t, const Duration(seconds: 1));
    connect.last.failConnect();
    await _frames(t, const Duration(seconds: 6));
    expect(find.text('Menyambung ulang…'), findsOneWidget);
  }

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

/// Lapisan chart yang sedang tampil dan lama animasinya (ms).
Map<String, double> _layers(WidgetTester t) {
  final SfCartesianChart chart = t.widget(find.byType(SfCartesianChart));
  String name(Object layer) => '${layer.runtimeType}'.split('<').first;
  return <String, double>{
    for (final CartesianSeries<dynamic, dynamic> s in chart.series)
      if (s.opacity > 0) name(s): s.animationDuration,
    for (final TechnicalIndicator<dynamic, dynamic> i in chart.indicators)
      name(i): i.animationDuration,
  };
}

/// Tahan candle paling kanan (atau di [fromRight] piksel dari tepi kanan chart) sampai kotak infonya
/// muncul. Jarinya masih menempel.
Future<TestGesture> _holdLastCandle(WidgetTester t, {double fromRight = 60}) async {
  final Rect chart = t.getRect(find.byType(SfCartesianChart));
  final TestGesture finger = await t.startGesture(chart.centerRight - Offset(fromRight, 0));
  await _frames(t, const Duration(seconds: 1));
  return finger;
}

/// Harga tutup candle paling baru yang digambar chart.
num? _lastClose(WidgetTester t) {
  final SfCartesianChart chart = t.widget<SfCartesianChart>(find.byType(SfCartesianChart));
  final CandleSeries<CandleItem, num> candles = chart.series.whereType<CandleSeries<CandleItem, num>>().first;
  return candles.dataSource!.last.close;
}

/// Candle [interval] sampai Desember 2026, satu per harga tutup di [closes] (yang terakhir paling
/// baru). Ekornya 4% ke atas dan ke bawah, volumenya sepersepuluh harganya.
List<CandleItem> _history(List<double> closes, {String interval = '1d'}) {
  final int last = closes.length - 1;
  return <CandleItem>[
    for (int i = 0; i <= last; i++)
      CandleItem(
        ts: switch (interval) {
          '5m' => DateTime.utc(2026, 12, 9, 8, 5 * (i - last)),
          '1w' => DateTime(2026, 12, 7 - 7 * (last - i)),
          '1M' => DateTime(2026, 12 - (last - i)),
          _ => DateTime(2026, 12, 9 - (last - i)),
        },
        open: closes[i],
        high: closes[i] * 1.04,
        low: closes[i] * .96,
        close: closes[i],
        volume: closes[i] ~/ 10,
      ),
  ];
}

/// Harga saham yang pernah jatuh separuh: [recent] candle terakhir di 5.000, sebelumnya 10.000.
List<double> _halved(int count, {required int recent}) => <double>[
  ...List<double>.filled(count - recent, 10000),
  ...List<double>.filled(recent, 5000),
];

/// Rentang yang tergambar di sumbu chart ke-[i]: 0 = candle, 1 = harga, 2 = RSI/MACD, 3 = volume.
/// Dibulatkan: rentang dari Syncfusion bisa meleset sepersekian (54,99999999999999).
(num, num) _axis(WidgetTester t, int i) {
  final dynamic range = (t.renderObject(find.byType(NumericAxis).at(i)) as dynamic).visibleRange;
  num rounded(dynamic value) => ((value as num) * 1000).round() / 1000;
  return (rounded(range.minimum), rounded(range.maximum));
}

/// Tinggi titik-titik [indicator] yang tampil di area chart: 0 = dasar, 1 = puncak.
List<double> _lineHeights(WidgetTester t, String indicator) {
  final dynamic line = t.renderObject(
    find.byWidgetPredicate((Widget w) => '${w.runtimeType}'.startsWith(indicator)),
  );
  final double width = line.size.width as double;
  final num bottom = line.yAxis.visibleRange.minimum as num;
  final num top = line.yAxis.visibleRange.maximum as num;
  return <double>[
    for (double x = 0; x <= width; x++)
      for (final dynamic point in (line.trackballInfo(Offset(x, 0)) as List<dynamic>?) ?? <dynamic>[])
        if ((point.position as Offset).dx >= 0 && (point.position as Offset).dx <= width)
          ((point.point.y as num) - bottom) / (top - bottom),
  ];
}

/// Geser chart [dx] piksel: positif menampilkan candle yang lebih lama.
Future<void> _pan(WidgetTester t, double dx) async {
  await t.timedDrag(
    find.byType(SfCartesianChart),
    Offset(dx, 0),
    const Duration(milliseconds: 300),
  );
  await _frames(t, const Duration(milliseconds: 200));
}

/// Zoom chart dengan dua jari yang masing-masing menjauh [apart] piksel dari tengah.
Future<void> _zoom(WidgetTester t, double apart) async {
  final Offset center = t.getCenter(find.byType(SfCartesianChart));
  final TestGesture left = await t.startGesture(center - const Offset(20, 0));
  final TestGesture right = await t.startGesture(center + const Offset(20, 0));
  await t.pump();
  for (int i = 0; i < 20; i++) {
    await left.moveBy(Offset(-apart / 20, 0));
    await right.moveBy(Offset(apart / 20, 0));
    await t.pump();
  }
  await left.up();
  await right.up();
  await _frames(t, const Duration(milliseconds: 300));
}

/// Label sumbu harga, dari bawah ke atas.
List<num> _labels(WidgetTester t) {
  final dynamic axis = t.renderObject(find.byType(NumericAxis).at(1));
  return <num>[
    for (final dynamic label in axis.visibleLabels as List<dynamic>)
      if (label.renderText != '') label.value as num,
  ];
}

/// Candle yang tampil tergambar utuh dan tidak gepeng, dengan ruang di bawahnya untuk volume.
void _expectFits(WidgetTester t, List<CandleItem> candles) {
  final (num first, num last) = _axis(t, 0);
  final List<CandleItem> shown = candles.sublist(first.round(), last.round() + 1);
  final double low = shown.map((CandleItem c) => c.low!).reduce(math.min);
  final double high = shown.map((CandleItem c) => c.high!).reduce(math.max);
  final (num bottom, num top) = _axis(t, 1);
  final String reason = 'candle $first..$last: harga $low..$high, sumbu $bottom..$top';
  expect(top, greaterThanOrEqualTo(high), reason: reason);
  expect((low - bottom) / (top - bottom), inInclusiveRange(.3, .5), reason: reason);
  expect((high - low) / (top - bottom), greaterThan(.4), reason: reason);
  expect(_axis(t, 3), (0, shown.map((CandleItem c) => c.volume!).reduce(math.max) * 3.2));

  // Labelnya harga yang valid (kelipatan fraksi harga), hanya di sebelah candle.
  final List<num> labels = _labels(t);
  expect(labels.length, inInclusiveRange(4, 12), reason: '$labels');
  expect(labels, everyElement(greaterThanOrEqualTo(low)));
  expect(labels.where((num price) => price % priceTickSize(high) != 0), isEmpty);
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

  group('dibuka tanpa sinyal', () {
    testWidgets('chart bilang gagal, bukan "belum ada data"; Coba lagi memuat semuanya', (t) async {
      final _Env env = _Env();
      await env.openOffline(t);
      expect(find.text('Chart gagal dimuat'), findsOneWidget);
      expect(find.text('Belum ada data chart'), findsNothing);
      expect(find.text('-'), findsNWidgets(4), reason: 'Ringkasan belum ada isinya');

      env.api
        ..down = false
        ..hold = Completer<void>();
      await t.tap(find.text('Coba lagi'));
      await _frames(t, const Duration(seconds: 1));
      expect(find.byType(StockDetailSkeleton), findsNothing, reason: 'selagi menunggu, hanya chart yang memuat');
      expect(find.byType(ChartSkeleton), findsOneWidget);
      expect(find.text('905'), findsOneWidget);

      env.api.hold!.complete();
      await _frames(t, const Duration(seconds: 1));
      expect(find.byType(SfCartesianChart), findsOneWidget);
      expect(find.text('-'), findsNothing);

      await env.stop(t);
    });

    testWidgets('tersambung lagi: halaman terisi sendiri', (t) async {
      final _Env env = _Env();
      await env.openOffline(t);

      env.api.down = false;
      env.connect.last.accept();
      await _frames(t, const Duration(seconds: 1));
      expect(find.byType(SfCartesianChart), findsOneWidget);
      expect(find.text('-'), findsNothing);
      expect(env.api.detailRequests, hasLength(2));

      await env.stop(t);
    });

    testWidgets('server masih menolak: dicoba sekali per sambungan', (t) async {
      final _Env env = _Env();
      await env.openOffline(t);

      env.connect.last.accept();
      await _frames(t, const Duration(seconds: 3));
      expect(env.api.detailRequests, hasLength(2));
      expect(find.text('Chart gagal dimuat'), findsOneWidget);

      env.connect.last.serverClose();
      await _frames(t, const Duration(seconds: 3));
      env.connect.last.accept();
      await _frames(t, const Duration(seconds: 3));
      expect(env.api.detailRequests, hasLength(3));

      await env.stop(t);
    });

    testWidgets('timeframe yang dipilih selagi putus yang dimuat', (t) async {
      final _Env env = _Env();
      await env.openOffline(t);
      await t.tap(find.text('5m'));
      await _frames(t, const Duration(seconds: 1));
      expect(find.text('Chart gagal dimuat'), findsOneWidget);

      env.api.down = false;
      env.connect.last.accept();
      await _frames(t, const Duration(seconds: 1));
      expect(env.api.candleRequests.last, '5m');
      await _holdLastCandle(t);
      expect(find.text('09 Dec 2026, 09:45'), findsOneWidget, reason: 'chart dibingkai sebagai 5m');

      await env.stop(t);
    });

    testWidgets('server kembali tapi harga live belum: ganti timeframe memuat semuanya', (t) async {
      final _Env env = _Env();
      await env.openOffline(t);

      env.api.down = false;
      await t.tap(find.text('5m'));
      await _frames(t, const Duration(seconds: 1));
      expect(find.byType(SfCartesianChart), findsOneWidget);
      expect(find.text('-'), findsNothing, reason: 'Ringkasan ikut terisi');

      await env.stop(t);
    });

    testWidgets('tab Broker ikut terisi saat tersambung lagi', (t) async {
      final _Env env = _Env();
      await env.openOffline(t);
      t.view.physicalSize = const Size(1500, 2400); // huruf tes lebih lebar dari huruf app
      await t.pump();
      await t.tap(find.text('Informasi Broker'));
      await _frames(t, const Duration(seconds: 1));
      expect(find.text('Gagal memuat data'), findsOneWidget);

      // Sambungan pertama: server masih menolak.
      env.connect.last.accept();
      await _frames(t, const Duration(seconds: 1));
      expect(find.text('Gagal memuat data'), findsOneWidget);

      env.connect.last.serverClose();
      await _frames(t, const Duration(seconds: 3));
      env.api.down = false;
      env.connect.last.accept();
      await _frames(t, const Duration(seconds: 1));
      expect(find.text('Gagal memuat data'), findsNothing);
      expect(find.text('YP'), findsOneWidget);
      expect(env.api.brokerListRequests, 3, reason: 'saat dibuka dan tiap tersambung, untuk warna kode broker');

      // Tidak ada lagi yang gagal: putus-sambung berikutnya tidak meminta apa pun.
      env.connect.last.serverClose();
      await _frames(t, const Duration(seconds: 5));
      env.connect.last.accept();
      await _frames(t, const Duration(seconds: 1));
      expect(env.api.brokerListRequests, 3);

      await env.stop(t);
    });
  });

  group('tab Informasi Broker: pintu ke Foreign Flow', () {
    for (final (String label, void Function(_FakeStocks api) prepare)
        in <(String, void Function(_FakeStocks))>[
          ('termuat', (_FakeStocks api) {}),
          ('kosong', (_FakeStocks api) => api.noBrokerRows = true),
          ('gagal', (_FakeStocks api) => api.down = true),
          ('masih dimuat', (_FakeStocks api) => api.hold = Completer<void>()),
        ]) {
      testWidgets('ringkasan broker $label: barisnya tampil dan membuka saham ini', (t) async {
        final _Env env = _Env();
        await env.start(t);
        t.view.physicalSize = const Size(1500, 2400); // huruf tes lebih lebar dari huruf app
        env.push();
        await _frames(t, const Duration(seconds: 1));
        env.connect.last.accept();
        await _frames(t, const Duration(seconds: 1));
        prepare(env.api);
        await t.tap(find.text('Informasi Broker'));
        await _frames(t, const Duration(seconds: 1));

        expect(find.text('Foreign Flow'), findsOneWidget);
        expect(find.text('Net beli dan jual asing per hari'), findsOneWidget);
        // Di atas ringkasan broker.
        expect(
          t.getTopLeft(find.text('Foreign Flow')).dy,
          lessThan(t.getTopLeft(find.text('Broker Summary')).dy),
        );
        expect(env.named, isEmpty);

        await t.tap(find.text('Net beli dan jual asing per hari'));
        await _frames(t, const Duration(seconds: 1));
        expect(env.named.single.name, AppRoutes.foreignFlow);
        expect(env.named.single.arguments, <String, dynamic>{
          'ticker': 'BBCA',
          'companyName': 'Bank Central Asia',
        });
        // Tab ini sendiri tidak meminta data Foreign Flow: itu urusan halamannya.
        expect(env.api.foreignFlowRequests, 0);
        expect(t.takeException(), isNull);

        env.api.hold?.complete();
        await env.stop(t);
      });
    }
  });

  testWidgets('tersambung selagi muatan pertama ditunggu, lalu muatan itu gagal: dimuat ulang', (t) async {
    final _Env env = _Env();
    env.api
      ..down = true
      ..hold = Completer<void>()
      ..candles = <String, List<CandleItem>>{
        '1d': _candles(<String>['2026-12-08T00:00:00', '2026-12-09T00:00:00']),
      };
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.accept();
    await _frames(t, const Duration(seconds: 1));
    expect(find.byType(StockDetailSkeleton), findsOneWidget);

    env.api.down = false;
    env.api.hold!.complete();
    await _frames(t, const Duration(seconds: 1));
    expect(env.api.detailRequests, hasLength(2));
    expect(find.byType(SfCartesianChart), findsOneWidget);

    await env.stop(t);
  });

  testWidgets('data sudah tampil, putus lalu tersambung lagi: tidak dimuat ulang', (t) async {
    final _Env env = _Env();
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.accept();
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.serverClose();
    await _frames(t, const Duration(seconds: 3));
    env.connect.last.accept();
    await _frames(t, const Duration(seconds: 1));
    expect(env.api.detailRequests, hasLength(1));

    await env.stop(t);
  });

  testWidgets('pindah ke saham lain yang gagal dimuat: saham lama tidak ikut dimuat ulang', (t) async {
    final _Env env = _Env();
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    env.connect.last.accept();
    await _frames(t, const Duration(seconds: 1));

    env.api.down = true;
    pushStockFromSearch(
      env.nav.currentContext!,
      env.stock('TLKM', 'Telkom Indonesia'),
      backToHome: true,
    );
    await _frames(t, const Duration(milliseconds: 100));
    expect(find.byType(StockDetailPage, skipOffstage: false), findsNWidgets(2), reason: 'masih berpindah');
    env.connect.last.accept();
    await _frames(t, const Duration(seconds: 1));
    expect(env.api.detailRequests, <String>['BBCA', 'TLKM', 'TLKM']);

    await env.stop(t);
  });

  group('baris timeframe di tengah: jarak ke label jam sama dengan jarak', () {
    Future<void> check(WidgetTester t, ThemeData theme, Finder chart) async {
      final _Env env = _Env();
      env.api.candles = <String, List<CandleItem>>{
        '1d': _candles(<String>['2026-12-08T00:00:00', '2026-12-09T00:00:00']),
      };
      await env.start(t, theme: theme);
      env.push();
      await _frames(t, const Duration(seconds: 1));
      env.connect.last.accept();
      env.tick(1010, 20, 2.02, date: '2026-12-08');
      await _frames(t, const Duration(seconds: 1));

      final Rect row = t.getRect(find.byType(ChipSegmentRow));
      final Rect label = t.getRect(
        find.descendant(of: find.byType(FreshnessLabel), matching: find.byType(Text)),
      );
      final double above = row.top - label.bottom;
      expect(above, greaterThanOrEqualTo(12), reason: 'tidak menempel ke label jam');
      expect(t.getRect(chart).top - row.bottom, closeTo(above, .5));

      await env.stop(t);
    }

    testWidgets('ke tombol chart di mode terang (kartunya menyatu dengan latar)', (t) async {
      await check(
        t,
        AppTheme.light,
        find.descendant(of: find.byType(FilledButton), matching: find.byType(Material)).first,
      );
    });

    testWidgets('ke tepi kartu chart di mode gelap', (t) async {
      await check(
        t,
        AppTheme.dark,
        find.descendant(of: find.byType(Card).first, matching: find.byType(Material)).first,
      );
    });
  });

  group('tombol TradingView', () {
    setUp(() => InAppWebViewPlatform.instance = FakeWebViewPlatform());

    Future<_Env> open(WidgetTester t) async {
      final _Env env = _Env();
      env.api.candles = <String, List<CandleItem>>{
        '1d': _candles(<String>['2026-12-08T00:00:00', '2026-12-09T00:00:00']),
      };
      await env.start(t, theme: AppTheme.dark);
      return env;
    }

    testWidgets('bertuliskan TradingView, membuka chart layar penuh', (t) async {
      final _Env env = await open(t);
      env.push();
      await _frames(t, const Duration(seconds: 1));
      expect(find.byTooltip('Grafik garis'), findsOneWidget);
      expect(find.byTooltip('Grafik candle'), findsOneWidget);

      await t.tap(find.widgetWithText(FilledButton, 'TradingView'));
      await _frames(t, const Duration(seconds: 1));
      expect(find.byType(TradingViewChartPage), findsOneWidget);

      await env.stop(t);
    });

    testWidgets('layar 360 dengan huruf 1,3x: tidak meluber', (t) async {
      final _Env env = await open(t);
      t.view.physicalSize = Size(360 * t.view.devicePixelRatio, 900 * t.view.devicePixelRatio);
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      env.push();
      await _frames(t, const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      final Rect button = t.getRect(find.widgetWithText(FilledButton, 'TradingView'));
      expect(button.right, lessThan(360));

      await env.stop(t);
    });
  });

  testWidgets('animasi chart: volume dan indikator selesai bersamaan dengan harganya', (t) async {
    final _Env env = _Env();
    env.api.candles = <String, List<CandleItem>>{
      '1d': _candles(<String>['2026-12-08T00:00:00', '2026-12-09T00:00:00']),
    };
    await env.start(t);
    t.view.physicalSize = const Size(2500, 2400); // semua tombol indikator terlihat
    env.push();
    await _frames(t, const Duration(seconds: 1));

    Future<void> tap(Finder finder) async {
      await t.tap(finder.last); // label tombol ada dua: pengukur lebar, lalu yang terlihat
      await _frames(t, const Duration(milliseconds: 600));
    }

    expect(_layers(t), <String, double>{'CandleSeries': 450, 'ColumnSeries': 450, 'SmaIndicator': 450});
    await tap(find.text('EMA'));
    expect(_layers(t), <String, double>{'CandleSeries': 450, 'ColumnSeries': 450, 'EmaIndicator': 450});
    await tap(find.text('BOLL'));
    await tap(find.text('RSI'));
    expect(
      _layers(t),
      <String, double>{'CandleSeries': 450, 'BollingerBandIndicator': 450, 'RsiIndicator': 450},
    );
    await tap(find.text('MACD'));
    await tap(find.byIcon(Icons.show_chart));
    expect(
      _layers(t),
      <String, double>{'AreaSeries': 450, 'BollingerBandIndicator': 450, 'MacdIndicator': 450},
    );

    await env.stop(t);
  });

  testWidgets('animasi dimatikan di HP: chart tampil tanpa animasi', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final _Env env = _Env();
    env.api.candles = <String, List<CandleItem>>{
      '1d': _candles(<String>['2026-12-08T00:00:00', '2026-12-09T00:00:00']),
    };
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    expect(_layers(t), <String, double>{'CandleSeries': 0, 'ColumnSeries': 0, 'SmaIndicator': 0});

    await env.stop(t);
  });

  testWidgets('dibuka ulang sesudah melihat 5m: chart lama tidak tampil sebagai 1D', (t) async {
    final _Env env = _Env();
    env.api.candles = <String, List<CandleItem>>{
      '1d': _candles(<String>['2026-12-08T00:00:00', '2026-12-09T00:00:00']),
      '5m': _candles(<String>['2026-12-09T09:40:00+07:00', '2026-12-09T09:45:00+07:00']),
    };
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    await t.tap(find.text('5m'));
    await _frames(t, const Duration(seconds: 1));
    env.nav.currentState!.pop();
    await _frames(t, const Duration(seconds: 1));

    env.api
      ..down = true
      ..hold = Completer<void>();
    env.push();
    await _frames(t, const Duration(seconds: 1));
    expect(env.api.candleRequests.last, '1d');
    await _holdLastCandle(t);
    expect(find.text('09 Dec 2026, 09:45'), findsOneWidget, reason: 'selama memuat: tetap 5m');

    env.api.hold!.complete();
    await _frames(t, const Duration(seconds: 1));
    expect(find.text('Chart gagal dimuat'), findsOneWidget);
    expect(find.byType(SfCartesianChart), findsNothing);

    await env.stop(t);
  });

  testWidgets('ganti timeframe gagal: chart bilang gagal, bukan chart timeframe lama', (t) async {
    final _Env env = _Env();
    env.api.candles = <String, List<CandleItem>>{
      '1d': _candles(<String>['2026-12-08T00:00:00', '2026-12-09T00:00:00']),
      '5m': _candles(<String>['2026-12-09T09:40:00+07:00', '2026-12-09T09:45:00+07:00']),
    };
    await env.start(t);
    env.push();
    await _frames(t, const Duration(seconds: 1));
    expect(find.byType(SfCartesianChart), findsOneWidget);

    env.api.down = true;
    await t.tap(find.text('5m'));
    await _frames(t, const Duration(seconds: 1));
    expect(find.text('Chart gagal dimuat'), findsOneWidget);
    expect(find.byType(SfCartesianChart), findsNothing);
    expect(find.text('1000'), findsOneWidget, reason: 'harga di atas tetap terlihat');

    env.api.down = false;
    await t.tap(find.text('Coba lagi'));
    await _frames(t, const Duration(seconds: 1));
    expect(env.api.candleRequests.last, '5m');
    await _holdLastCandle(t);
    expect(find.text('09 Dec 2026, 09:45'), findsOneWidget, reason: 'chart dibingkai sebagai 5m');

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

    final TestGesture finger = await _holdLastCandle(t);
    expect(find.text('09 Dec 2026'), findsOneWidget);
    await finger.up();
    await t.pump();

    await t.tap(find.text('5m'));
    await _frames(t, const Duration(seconds: 1));
    await _holdLastCandle(t);
    expect(find.text('09 Dec 2026, 09:45'), findsOneWidget);

    await env.stop(t);
  });

  for (final (String mode, ThemeData theme) in <(String, ThemeData)>[
    ('terang', AppTheme.light),
    ('gelap', AppTheme.dark),
  ]) {
    testWidgets('kotak info chart, mode $mode: ikut digeser, hilang saat jari dilepas', (t) async {
      final _Env env = _Env();
      env.api.candles = <String, List<CandleItem>>{
        '1d': _candles(<String>['2026-12-07T00:00:00', '2026-12-08T00:00:00', '2026-12-09T00:00:00']),
      };
      await env.start(t, theme: theme);
      env.push();
      await _frames(t, const Duration(seconds: 1));

      final TestGesture finger = await _holdLastCandle(t);
      final Finder date = find.text('09 Dec 2026');
      final BoxDecoration box =
          t.widget<Container>(find.ancestor(of: date, matching: find.byType(Container)).first).decoration!
              as BoxDecoration;
      final Brightness background = ThemeData.estimateBrightnessForColor(box.color!.withValues(alpha: 1));
      expect(background, theme.brightness, reason: 'warna kotak ikut mode');
      for (final String text in <String>['09 Dec 2026', 'Volume']) {
        final Color? ink = t
            .renderObject<RenderParagraph>(find.descendant(of: find.text(text), matching: find.byType(RichText)))
            .text
            .style
            ?.color;
        expect(ThemeData.estimateBrightnessForColor(ink!), isNot(background), reason: '"$text" terbaca');
      }

      final TrackballBehavior hold = t
          .widget<SfCartesianChart>(find.byType(SfCartesianChart))
          .trackballBehavior!;
      expect(hold.chartPointInfo, isNotEmpty, reason: 'garis tegaknya tetap tampil');

      await finger.moveBy(const Offset(-150, 0));
      await t.pump();
      expect(date, findsNothing);
      expect(find.text('08 Dec 2026'), findsOneWidget);
      expect(hold.chartPointInfo, isNotEmpty, reason: 'garis tegaknya tetap tampil');

      env.connect.last.accept();
      env.tick(1010, 20, 2.02, date: '2026-12-09');
      await _frames(t, const Duration(seconds: 1));
      expect(find.text('08 Dec 2026'), findsOneWidget);
      expect(hold.chartPointInfo, isNotEmpty, reason: 'harga live masuk: garisnya tidak hilang');

      await finger.up();
      await _frames(t, const Duration(milliseconds: 100));
      expect(hold.chartPointInfo, isEmpty);
      expect(_lastClose(t), 1010, reason: 'harga live yang masuk selama ditahan');
      expect(find.text('08 Dec 2026'), findsNothing);
      expect(find.text('Volume'), findsNothing);

      await env.stop(t);
    });
  }

  group('skala chart mengikuti candle yang tampil', () {
    /// Detail saham yang candle 1D-nya [closes], lalu tombol indikator [tap] diketuk (MA dan VOL
    /// menyala dari awal).
    Future<_Env> open(WidgetTester t, List<double> closes, {String? tap}) async {
      final _Env env = _Env();
      env.api.candles = <String, List<CandleItem>>{'1d': _history(closes)};
      await env.start(t);
      env.push();
      await _frames(t, const Duration(seconds: 1));
      if (tap != null) {
        await t.tap(find.text(tap).last);
        await _frames(t, const Duration(seconds: 1));
      }
      return env;
    }

    for (final (String label, String interval, int count, int shown) in <(String, String, int, int)>[
      ('5m', '5m', 152, 97), // candle hari ini saja
      ('1D', '1d', 300, 91), // 90 hari
      ('1W', '1w', 102, 52),
      ('1M', '1M', 24, 12),
    ]) {
      testWidgets('$label: harga lama baru ikut dihitung saat digeser ke sana', (t) async {
        final _Env env = await open(t, _halved(300, recent: 91), tap: 'MA');
        final List<CandleItem> candles = _history(_halved(count, recent: shown), interval: interval);
        env.api.candles[interval] = candles;
        await t.tap(find.text(label));
        await _frames(t, const Duration(seconds: 1));

        expect(_axis(t, 0), (count - shown, count - 1));
        _expectFits(t, candles);

        await _pan(t, 150);
        expect(_axis(t, 0).$1, lessThan(count - shown - 1));
        _expectFits(t, candles);

        await env.stop(t);
      });
    }

    testWidgets('digeser ke candle lama: ikut menyesuaikan, lalu kembali', (t) async {
      final List<double> closes = _halved(300, recent: 120);
      final List<CandleItem> candles = _history(closes);
      final _Env env = await open(t, closes);
      expect(_axis(t, 0), (209, 299));
      _expectFits(t, candles);

      await _pan(t, 200);
      expect(_axis(t, 0).$1, lessThan(179), reason: 'harga lama masuk dari kiri');
      expect(_axis(t, 0).$2, greaterThan(180));
      _expectFits(t, candles);

      await _pan(t, 300);
      expect(_axis(t, 0).$2, lessThan(179), reason: 'tinggal harga lama');
      _expectFits(t, candles);

      await _pan(t, -600);
      expect(_axis(t, 0), (209, 299));
      _expectFits(t, candles);

      await env.stop(t);
    });

    testWidgets('di-zoom: ikut menyesuaikan', (t) async {
      final List<double> closes = _halved(300, recent: 75);
      final _Env env = await open(t, closes, tap: 'MA');
      expect(_axis(t, 1).$2, greaterThan(10000));

      await _zoom(t, 60);
      expect(_axis(t, 0).$1, greaterThan(225), reason: 'tinggal harga baru');
      _expectFits(t, _history(closes));

      await env.stop(t);
    });

    testWidgets('candle di tepi layar: dihitung hanya kalau terlihat', (t) async {
      final List<double> closes = List<double>.filled(300, 5000);
      closes[200] = 20000; // lebar candle 0,7: terlihat dari 199,65 sampai 200,35
      final List<CandleItem> candles = _history(closes);
      final _Env env = await open(t, closes, tap: 'MA');
      final TestGesture finger = await t.startGesture(t.getCenter(find.byType(SfCartesianChart)));
      await finger.moveBy(const Offset(20, 0));
      await t.pump();

      // [right] = tepi kanan layar, selain itu tepi kirinya.
      for (final (bool right, double from, double to, bool visible) in <(bool, double, double, bool)>[
        (false, 200.55, 200.95, false),
        (false, 200.05, 200.3, true),
        (true, 199.7, 199.95, true),
        (true, 199.05, 199.45, false),
      ]) {
        num edge() => right ? _axis(t, 0).$2 : _axis(t, 0).$1;
        for (int i = 0; i < 100 && edge() >= to; i++) {
          await finger.moveBy(Offset(math.max(.4, (edge() - to) * 1.5), 0));
          await t.pump();
        }
        await t.pump();
        expect(edge(), inInclusiveRange(from, to));
        _expectFits(t, candles);
        expect(_axis(t, 1).$2, visible ? greaterThan(20000) : lessThan(6000), reason: '${_axis(t, 0)}');
      }

      await finger.up();
      await env.stop(t);
    });

    testWidgets('digeser tanpa mengubah skala: chart tidak dibangun ulang', (t) async {
      final _Env env = await open(t, List<double>.filled(300, 5000));
      final Widget chart = t.widget(find.byType(SfCartesianChart));
      await _pan(t, 200);
      expect(_axis(t, 0).$1, lessThan(180));
      expect(t.widget(find.byType(SfCartesianChart)), same(chart));

      await env.stop(t);
    });

    testWidgets('harga live tidak mereset geseran', (t) async {
      final _Env env = await open(t, _halved(300, recent: 120));
      env.connect.last.accept();
      await _pan(t, 100);
      final ((num, num), (num, num)) before = (_axis(t, 0), _axis(t, 1));
      expect(before.$1.$2, lessThan(290), reason: 'candle hari ini sudah di luar layar');

      env.tick(7000, 2000, 40, date: '2026-12-09');
      await _frames(t, const Duration(seconds: 1));
      expect(find.text('7000'), findsOneWidget);
      expect((_axis(t, 0), _axis(t, 1)), before);

      await _pan(t, -300);
      expect(_axis(t, 0), (209, 299));
      expect(_axis(t, 1).$2, inInclusiveRange(7000, 7500), reason: 'candle hari ini naik ke 7.000');

      await env.stop(t);
    });

    testWidgets('ganti timeframe sesudah digeser: mulai lagi dari frame awal', (t) async {
      final List<double> closes = _halved(300, recent: 120);
      final _Env env = await open(t, closes);
      env.api.candles['1w'] = _history(_halved(102, recent: 70), interval: '1w');
      await _pan(t, 500);
      expect(_axis(t, 0).$2, lessThan(179));

      await t.tap(find.text('1W'));
      await _frames(t, const Duration(seconds: 1));
      _expectFits(t, env.api.candles['1w']!);

      await t.tap(find.text('1D'));
      await _frames(t, const Duration(seconds: 1));
      expect(_axis(t, 0), (209, 299));
      _expectFits(t, env.api.candles['1d']!);

      await env.stop(t);
    });

    // Harga jatuh dari 8.000 tepat sebelum frame awal: rata-ratanya masih jauh di atas candle.
    for (final (String label, String indicator) in <(String, String)>[
      ('MA', 'SmaIndicatorWidget'),
      ('EMA', 'EmaIndicatorWidget'),
      ('BOLL', 'BollingerIndicatorWidget'),
    ]) {
      testWidgets('garis $label tidak terpotong', (t) async {
        final List<double> closes = <double>[
          ...List<double>.filled(205, 8000),
          ...List<double>.filled(95, 5000),
        ];
        final _Env env = await open(t, closes, tap: label == 'MA' ? null : label);
        expect(_axis(t, 0), (209, 299));
        final List<double> heights = _lineHeights(t, indicator);
        expect(heights, everyElement(inInclusiveRange(.3, 1)));
        expect(heights.reduce(math.max), greaterThan(.85), reason: 'skalanya tidak berlebihan');

        await env.stop(t);
      });
    }

    testWidgets('BOLL di bawah nol: label harganya tidak minus', (t) async {
      final List<double> closes = <double>[
        ...List<double>.filled(225, 20000),
        ...List<double>.filled(75, 5000),
      ];
      final _Env env = await open(t, closes, tap: 'BOLL');
      expect(_labels(t).first, 0);

      await env.stop(t);
    });

    // Harga jatuh jauh sebelum frame awal: garisnya sudah lama menempel lagi di candle.
    for (final String label in <String>['EMA', 'BOLL']) {
      testWidgets('$label: jatuhnya harga di luar layar tidak membuatnya gepeng', (t) async {
        final List<double> closes = _halved(300, recent: 150);
        final _Env env = await open(t, closes, tap: label);
        expect(_axis(t, 0), (209, 299));
        _expectFits(t, _history(closes));

        await env.stop(t);
      });
    }

    for (final (String drop, int recent) in <(String, int)>[
      ('di luar layar', 120),
      ('di layar', 40),
    ]) {
      testWidgets('MACD mengisi zonanya: harga jatuh $drop', (t) async {
        final _Env env = await open(t, _halved(300, recent: recent));
        t.view.physicalSize = const Size(2500, 2400); // semua tombol indikator terlihat
        await t.pump();
        await t.tap(find.text('MACD').last);
        await _frames(t, const Duration(seconds: 1));
        expect(_axis(t, 0), (209, 299));
        final List<double> heights = _lineHeights(t, 'MacdIndicatorWidget');
        expect(heights.reduce(math.min), closeTo(1 / 41, .005), reason: 'menyentuh dasar zonanya');
        expect(heights, everyElement(lessThan(.3)), reason: 'tidak menabrak candle');

        await env.stop(t);
      });
    }

    testWidgets('MACD: garis nolnya tetap terlihat saat di-zoom', (t) async {
      // Naik 5% per candle: garis MACD, sinyal, dan histogramnya jauh di atas nol.
      final _Env env = await open(t, <double>[
        ...List<double>.filled(230, 1000),
        for (int i = 1; i <= 70; i++) 1000 * math.pow(1.05, math.min(i, 40)).toDouble(),
      ]);
      t.view.physicalSize = const Size(2500, 2400); // semua tombol indikator terlihat
      await t.pump();
      await t.tap(find.text('MACD').last);
      await _frames(t, const Duration(seconds: 1));
      await _zoom(t, 60);
      await _zoom(t, 150);
      final (num first, num last) = _axis(t, 0);
      expect(last - first, lessThan(5));
      expect(_axis(t, 2).$1, lessThanOrEqualTo(0));

      await env.stop(t);
    });

    testWidgets('ruang di bawah candle hanya saat ada volume, RSI, atau MACD', (t) async {
      final List<double> closes = _halved(300, recent: 120);
      final _Env env = await open(t, closes);
      t.view.physicalSize = const Size(2500, 2400); // semua tombol indikator terlihat
      await t.pump();
      for (final String indicator in <String>['RSI', 'MACD', 'VOL']) {
        await t.tap(find.text(indicator).last);
        await _frames(t, const Duration(seconds: 1));
        _expectFits(t, env.api.candles['1d']!);
      }
      await t.tap(find.text('VOL').last);
      await _frames(t, const Duration(seconds: 1));
      expect(_axis(t, 1), (4800, 5200));

      await env.stop(t);
    });

    testWidgets('mode garis: garis indikator tetap ada dan mengikuti harga', (t) async {
      final _Env env = await open(t, _halved(300, recent: 120));
      env.connect.last.accept();
      final List<double> candleMode = _lineHeights(t, 'SmaIndicatorWidget');
      expect(candleMode, isNotEmpty);

      await t.tap(find.byIcon(Icons.show_chart));
      await _frames(t, const Duration(seconds: 1));
      await _pan(t, 100);
      await _pan(t, -300);
      expect(_lineHeights(t, 'SmaIndicatorWidget'), candleMode);

      env.tick(7000, 2000, 40, date: '2026-12-09');
      await _frames(t, const Duration(seconds: 1));
      final (num bottom, num top) = _axis(t, 1);
      final double lastMA = bottom + _lineHeights(t, 'SmaIndicatorWidget').last * (top - bottom);
      expect(lastMA, closeTo((13 * 5000 + 7000) / 14, 5));

      await _holdLastCandle(t, fromRight: 100);
      expect(find.textContaining(RegExp(r'^\d\d \w{3} 2026$')), findsOneWidget);

      await t.tap(find.byIcon(Icons.candlestick_chart));
      await _frames(t, const Duration(milliseconds: 100));
      final dynamic candles = t.renderObject(find.byType(CandleSeries<CandleItem, num>));
      expect(candles.animationController.isAnimating, isTrue, reason: 'candle tumbuh lagi');

      await env.stop(t);
    });

    testWidgets('kotak info tidak menutupi candle yang ditahan', (t) async {
      final _Env env = await open(t, List<double>.filled(300, 5000));
      await _pan(t, 400);
      expect(_axis(t, 0).$2, lessThan(209));

      await _holdLastCandle(t, fromRight: 100);
      final Finder date = find.textContaining(RegExp(r'^\d\d \w{3} 2026$'));
      final double middle = t.getCenter(find.byType(SfCartesianChart)).dx;
      expect(t.getCenter(date).dx, lessThan(middle), reason: 'candle di kanan: kotaknya di kiri');

      await env.stop(t);
    });
  });
}
