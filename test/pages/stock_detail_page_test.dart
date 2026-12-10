import 'dart:async';

import 'package:cuan_app/components/chip_segment_row.dart';
import 'package:cuan_app/components/freshness_label.dart';
import 'package:cuan_app/components/price_change.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/data/model/broker_summary_row.dart';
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

  /// Diisi: jawaban menggantung sampai ini selesai. Gagal atau tidaknya ikut [down] saat diminta.
  Completer<void>? hold;

  /// Saham yang diminta, berurutan.
  final List<String> detailRequests = <String>[];

  /// Timeframe yang diminta, berurutan.
  final List<String> candleRequests = <String>[];

  /// Berapa kali daftar broker diminta.
  int brokerListRequests = 0;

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
    for (final CartesianSeries<dynamic, dynamic> s in chart.series) name(s): s.animationDuration,
    for (final TechnicalIndicator<dynamic, dynamic> i in chart.indicators)
      name(i): i.animationDuration,
  };
}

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

    testWidgets('ke ikon chart di mode terang (kartunya menyatu dengan latar)', (t) async {
      await check(t, AppTheme.light, find.byIcon(Icons.show_chart));
    });

    testWidgets('ke tepi kartu chart di mode gelap', (t) async {
      await check(
        t,
        AppTheme.dark,
        find.descendant(of: find.byType(Card).first, matching: find.byType(Material)).first,
      );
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

    await _holdLastCandle(t);
    expect(find.text('09 Dec 2026'), findsOneWidget);

    await t.tap(find.text('5m'));
    await _frames(t, const Duration(seconds: 1));
    await _holdLastCandle(t);
    expect(find.text('09 Dec 2026, 09:45'), findsOneWidget);

    await env.stop(t);
  });
}
