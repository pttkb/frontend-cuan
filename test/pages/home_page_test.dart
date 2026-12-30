import 'dart:async';

import 'package:cuan_app/components/chart_detail_box.dart';
import 'package:cuan_app/components/chip_segment_row.dart';
import 'package:cuan_app/components/lazy_tab_stack.dart';
import 'package:cuan_app/components/news_card.dart';
import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/news_service.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/home_page.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../support/fake_news_service.dart';
import '../support/fake_web_socket.dart';

Ohlc _bar(DateTime time) =>
    Ohlc(time: time, open: 7000, high: 7010, low: 6990, close: 7005, volume: 1);

/// Backend palsu: IHSG menit 10 Des 2026 pukul 09:00-11:59 WIB, harian 4-10 Des 2026.
class _FakeStocks implements StocksService {
  List<StockListItem> watchlist = <StockListItem>[];

  /// Diisi: chart IHSG menggantung sampai ini selesai.
  Completer<void>? hold;

  /// Banyaknya candle menit sejak 09:00.
  int minutes = 180;

  @override
  Future<ChartPayload> getIhsgChartWithIndicators({
    String interval = '1d',
    int limit = 60,
  }) async {
    await hold?.future;
    return ChartPayload(
      candles: interval == '1m'
          ? <Ohlc>[for (int i = 0; i < minutes; i++) _bar(DateTime.utc(2026, 12, 10, 2, i))]
          : <Ohlc>[for (final int day in <int>[4, 7, 8, 9, 10]) _bar(DateTime.utc(2026, 12, day))],
    );
  }

  @override
  Future<List<StockListItem>> list({String? filter, int limit = 10}) async =>
      filter == 'watchlist' ? watchlist : <StockListItem>[];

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

/// Home dengan backend dan harga live palsu.
class _Env {
  final FakeConnector connect = FakeConnector();
  final _FakeStocks api = _FakeStocks();
  final FakeNewsService news = FakeNewsService((_) => newsPage([]));

  /// Tab menu bawah yang memuat Home sedang dibuka.
  final ValueNotifier<bool> tabActive = ValueNotifier<bool>(true);
  late final StocksProvider stocks = StocksProvider(
    api,
    _NoAuth(),
    openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
  );

  Future<void> start(WidgetTester t, {double width = 1080, ThemeData? theme}) async {
    t.view.physicalSize = Size(width, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await initializeDateFormatting('id_ID');
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StocksProvider>.value(value: stocks),
          Provider<NewsService>.value(value: news),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light,
          home: ValueListenableBuilder<bool>(
            valueListenable: tabActive,
            builder: (_, bool active, Widget? home) => TabActive(active: active, child: home!),
            child: const HomePage(),
          ),
          onGenerateRoute: (RouteSettings route) =>
              MaterialPageRoute<void>(settings: route, builder: (_) => Scaffold(body: Text('rute ${route.name}'))),
        ),
      ),
    );
    await _frames(t);
  }

  /// Koneksi yang masih dipegang app: tersambung, atau menunggu dijawab.
  List<FakeWebSocket> open() =>
      connect.sockets.where((FakeWebSocket s) => !s.closedByClient).toList();

  /// Sambungkan semuanya, lalu kirim harga: IHSG 5.288 naik 25, BBCA Rp 6.000.
  void ticks({int last = 5288}) {
    for (final FakeWebSocket s in open()) {
      s.accept();
      s.serverSend(
        s.uri.path == '/ws/ihsg'
            ? '{"type":"ihsg_tick","data":{"last":$last,"change_point":25,"change_pct":0.48,'
                  '"data_date":"2026-12-08","as_of":"2026-12-08T12:20:00+07:00"}}'
            : '{"type":"tick","data":{"BBCA":{"last":6000,"change_point":125,"change_pct":2.13,'
                  '"date":"2026-12-08","as_of":"2026-12-08T12:20:00+07:00"}}}',
      );
    }
  }

  Future<void> stop(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    stocks.dispose();
    await t.pump(const Duration(seconds: 30));
  }
}

/// Tulisan di sumbu bawah chart IHSG (digambar di kanvas, jadi tidak bisa dicari dengan find.text).
List<String> _axisLabels(WidgetTester t) {
  final dynamic axis = t.renderObject(find.byType(DateTimeCategoryAxis));
  return <String>[for (final dynamic label in axis.visibleLabels) label.text as String];
}

void main() {
  testWidgets('sumbu bawah chart IHSG: jam WIB di 1D, tanggal di rentang lain', (t) async {
    final _Env env = _Env();
    await env.start(t);

    final List<String> hours = _axisLabels(t);
    expect(hours.length, greaterThan(1));
    expect(hours.first, '09:00');
    expect(hours, everyElement(matches(RegExp(r'^(09|10|11):\d\d$'))));

    await t.tap(find.text('1W'));
    await _frames(t);
    final List<String> days = _axisLabels(t);
    expect(days.first, '04 Dec');
    expect(days, everyElement(matches(RegExp(r'^\d\d Dec$'))));

    await env.stop(t);
  });

  group('kartu News', () {
    testWidgets('2 berita terbaru di bawah chart; Lihat semua membuka News', (t) async {
      final _Env env = _Env();
      env.news.autoReply = (_) => newsPage([news('1'), news('2')], next: 'c1');
      await env.start(t);
      expect(env.news.calls, hasLength(1), reason: 'cukup dua, tidak menyambung halaman');
      expect(env.news.calls.single.limit, 2);
      expect(find.text('Berita 1'), findsOneWidget);
      expect(find.text('Berita 2'), findsOneWidget);
      final Rect card = t.getRect(find.byType(NewsCard));
      expect(card.top, greaterThan(t.getRect(find.byType(SfCartesianChart)).bottom));
      expect(card.bottom, lessThanOrEqualTo(t.getRect(find.byType(TabBar)).top));

      await t.tap(find.text('Lihat semua'));
      await _frames(t);
      expect(find.text('rute /news'), findsOneWidget);

      await env.stop(t);
    });

    testWidgets('selama memuat tingginya sama: tab saham di bawahnya tidak bergeser', (t) async {
      final _Env env = _Env();
      env.news.autoReply = null;
      // Huruf tes jauh lebih lebar dari huruf asli: di lebar ini barisnya muat seperti di HP.
      await env.start(t, width: 1500);
      final double before = t.getTopLeft(find.byType(TabBar)).dy;
      final String title = 'Emiten tambang umumkan rencana pembagian dividen interim ' * 3;
      env.news.reply(
        0,
        newsPage([
          news('1', title: title, tickers: ['BUMI']),
          news('2', title: title, tickers: ['BBCA']),
        ]),
      );
      await _frames(t);
      expect(find.text(title), findsNWidgets(2));
      expect(t.getTopLeft(find.byType(TabBar)).dy, closeTo(before, 2));

      await env.stop(t);
    });

    testWidgets('belum ada berita', (t) async {
      final _Env env = _Env();
      env.news.autoReply = null;
      await env.start(t);
      env.news.reply(0, newsPage([], refreshing: true));
      await _frames(t);
      expect(find.text('Belum ada berita.'), findsNothing, reason: 'server masih mengambilnya');
      await t.pump(const Duration(seconds: 4));
      env.news.reply(1, newsPage([]));
      await _frames(t);
      expect(find.text('Belum ada berita.'), findsOneWidget);

      await env.stop(t);
    });

    testWidgets('gagal: Home lainnya tetap jalan, dicoba lagi saat Home atau app dibuka lagi', (t) async {
      final _Env env = _Env();
      env.news.autoReply = null;
      await env.start(t);
      env.news.fail(0);
      await _frames(t);
      expect(find.text('Berita belum bisa dimuat.'), findsOneWidget);
      expect(find.byType(SfCartesianChart), findsOneWidget);

      env.tabActive.value = false;
      await _frames(t);
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(env.news.calls, hasLength(1), reason: 'Home sedang tidak dilihat');
      env.tabActive.value = true;
      await _frames(t);
      expect(env.news.calls, hasLength(2));
      env.news.fail(1);
      await _frames(t);

      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(env.news.calls, hasLength(3));
      env.news.fail(2);
      await _frames(t);

      await t.tap(find.text('Lihat semua'));
      await _frames(t);
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await _frames(t);
      expect(env.news.calls, hasLength(4), reason: 'kembali dari halaman News');
      env.news.reply(3, newsPage([news('1')]));
      await _frames(t);
      expect(find.text('Berita 1'), findsOneWidget);

      await env.stop(t);
    });

    testWidgets('daftar saham ditarik ke bawah: News ikut dimuat ulang', (t) async {
      final _Env env = _Env();
      await env.start(t);
      for (final String tab in <String>['WatchList', 'Top Gainers']) {
        final int before = env.news.calls.length;
        await t.tap(find.text(tab));
        await _frames(t);
        final Offset below = t.getBottomLeft(find.byType(TabBar)) + const Offset(200, 60);
        final TestGesture finger = await t.startGesture(below);
        for (int i = 0; i < 6; i++) {
          await finger.moveBy(const Offset(0, 40));
          await t.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await _frames(t);
        expect(env.news.calls, hasLength(before + 1), reason: tab);
      }

      await env.stop(t);
    });
  });

  group('ganti rentang IHSG', () {
    testWidgets('sorotan meluncur ke pilihan baru, seperti di detail saham', (t) async {
      final _Env env = _Env();
      await env.start(t);
      ChipSegmentRow row() => t.widget(find.byType(ChipSegmentRow));
      expect(find.byType(ChoiceChip), findsNothing);
      expect(row().items, <String>['1D', '1W', '1M', '3M', 'YTD', '1Y']);
      expect(row().selectedIndex, 0);
      expect(row().background, AppTheme.lightScheme.surface, reason: 'barisnya di atas kartu');

      await t.tap(find.text('YTD'));
      await t.pump();
      expect(row().selectedIndex, 4);
      expect(env.stocks.indexInterval, 'YTD');

      await env.stop(t);
    });

    testWidgets('selama dimuat, chart dan perubahannya masih milik rentang lama', (t) async {
      final _Env env = _Env();
      await env.start(t);
      env.ticks();
      await _frames(t);
      const String today = '+25  (+0.48%)';
      const String week = '-1717.00  (-24.51%)'; // 7005 -> 5288
      expect(find.text(today), findsOneWidget);

      env.api.hold = Completer<void>();
      await t.tap(find.text('1W'));
      await _frames(t);
      expect(_axisLabels(t).first, '09:00');
      expect(find.text(today), findsOneWidget);

      env.api.hold!.complete();
      await _frames(t);
      expect(_axisLabels(t).first, '04 Dec');
      expect(find.text(week), findsOneWidget);

      env.api.hold = Completer<void>();
      await t.tap(find.text('1D'));
      await _frames(t);
      expect(_axisLabels(t).first, '04 Dec');
      expect(find.text(week), findsOneWidget);

      env.api.hold!.complete();
      await _frames(t);
      expect(_axisLabels(t).first, '09:00');
      expect(find.text(today), findsOneWidget);

      await env.stop(t);
    });

    testWidgets('baris rentang tidak bergeser saat tulisan perubahan memanjang', (t) async {
      final _Env env = _Env();
      // Huruf tes jauh lebih lebar dari huruf asli: di lebar ini tulisannya muat seperti di HP.
      await env.start(t, width: 1500);
      env.ticks();
      await _frames(t);
      final double top = t.getTopLeft(find.byType(ChipSegmentRow)).dy;

      await t.tap(find.text('1W'));
      await _frames(t);
      expect(find.text('-1717.00  (-24.51%)'), findsOneWidget);
      expect(t.getTopLeft(find.byType(ChipSegmentRow)).dy, top);

      await env.stop(t);
    });

    testWidgets('chart baru beranimasi dari awal; penyegaran berkala tidak', (t) async {
      final _Env env = _Env();
      await env.start(t);
      State<StatefulWidget> chart() => t.state(find.byType(SfCartesianChart));
      final State<StatefulWidget> day = chart();

      env.api.minutes += 1;
      await env.stocks.refreshIndexQuietly();
      await _frames(t);
      expect(env.stocks.ihsgCandles, hasLength(181));
      expect(chart(), same(day));

      await t.tap(find.text('1W'));
      await _frames(t);
      expect(chart(), isNot(same(day)));

      await env.stop(t);
    });

    testWidgets('animasi dimatikan di HP: chart tampil tanpa animasi', (t) async {
      double duration() =>
          t.widget<SfCartesianChart>(find.byType(SfCartesianChart)).series.single.animationDuration;
      final _Env env = _Env();
      await env.start(t);
      expect(duration(), 450);

      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _frames(t);
      expect(duration(), 0);
      await t.tap(find.byIcon(Icons.candlestick_chart));
      await _frames(t);
      expect(duration(), 0, reason: 'mode candle');

      await env.stop(t);
    });
  });

  group('kotak detail IHSG', () {
    final Finder box = find.byType(ChartDetailBox);
    SfCartesianChart chart(WidgetTester t) => t.widget(find.byType(SfCartesianChart));

    /// Ketuk candle pukul 10:00-an, di tengah chart.
    Future<void> tapChart(WidgetTester t) async {
      await t.tapAt(t.getCenter(find.byType(SfCartesianChart)));
      await t.pump(const Duration(milliseconds: 100));
    }

    for (final (String mode, ThemeData theme) in <(String, ThemeData)>[
      ('terang', AppTheme.light),
      ('gelap', AppTheme.dark),
    ]) {
      testWidgets('mode $mode: 1x ketuk, kotak dan garisnya tampil 3 detik', (t) async {
        final _Env env = _Env();
        await env.start(t, theme: theme);
        env.ticks();
        await _frames(t);
        expect(box, findsNothing);

        await tapChart(t);
        final ChartDetailBox detail = t.widget(box);
        expect(detail.title, matches(RegExp(r'^\d\d:\d\d$')));
        expect(<String>[for (final ChartDetailRow row in detail.rows) '${row.label} ${row.value}'], <String>[
          'High 7010',
          'Low 6990',
          'Open 7000',
          'Close 7005',
          'Volume 1',
          'Chg +1742 (+33.10%)', // dari penutupan kemarin: 5288 - 25
        ]);
        final BoxDecoration deco =
            t.widget<Container>(find.descendant(of: box, matching: find.byType(Container)).first).decoration!
                as BoxDecoration;
        expect(deco.color!.withValues(alpha: 1), theme.colorScheme.surface, reason: 'warna kotak ikut mode');
        final TrackballBehavior line = chart(t).trackballBehavior!;
        expect(line.chartPointInfo, isNotEmpty, reason: 'garis tegaknya tampil');
        expect(line.lineDashArray, <double>[4, 4], reason: 'sama dengan Foreign Flow');

        env.ticks(last: 5300);
        await t.pump(const Duration(seconds: 2));
        expect(box, findsOneWidget);
        expect(line.chartPointInfo, isNotEmpty, reason: 'harga live masuk: garisnya tidak hilang');

        await t.pump(const Duration(milliseconds: 1500));
        await t.pump();
        expect(box, findsNothing);
        expect(line.chartPointInfo, isEmpty, reason: 'garis hilang bersama kotaknya');

        await env.stop(t);
      });
    }

    testWidgets('selama jari menempel kotaknya tetap ada, ikut digeser', (t) async {
      final _Env env = _Env();
      await env.start(t);
      await tapChart(t); // hitungan 3 detik dari ketukan ini tidak berlaku lagi
      await t.pump(const Duration(seconds: 2));
      final TestGesture finger = await t.startGesture(t.getCenter(find.byType(SfCartesianChart)));
      await t.pump(const Duration(seconds: 5));
      final String first = t.widget<ChartDetailBox>(box).title;

      await finger.moveBy(const Offset(60, 0));
      await t.pump(const Duration(seconds: 5));
      expect(t.widget<ChartDetailBox>(box).title.compareTo(first), greaterThan(0));
      expect(chart(t).trackballBehavior!.chartPointInfo, isNotEmpty);

      await finger.up();
      await t.pump(const Duration(milliseconds: 3100));
      expect(box, findsNothing);

      await env.stop(t);
    });

    testWidgets('langsung digeser kanan-kiri: garisnya ikut, tidak hilang', (t) async {
      final _Env env = _Env();
      await env.start(t);
      final TestGesture finger = await t.startGesture(t.getCenter(find.byType(SfCartesianChart)));
      await t.pump(const Duration(milliseconds: 16));
      final String first = t.widget<ChartDetailBox>(box).title;
      final TrackballBehavior line = chart(t).trackballBehavior!;
      for (final double dx in <double>[3, -3]) {
        for (int i = 0; i < 20; i++) {
          await finger.moveBy(Offset(dx, 0));
          await t.pump(const Duration(milliseconds: 16));
          expect(line.chartPointInfo, isNotEmpty, reason: 'geseran ke-$i ($dx): garisnya tetap ada');
        }
        if (dx > 0) expect(t.widget<ChartDetailBox>(box).title.compareTo(first), greaterThan(0));
      }
      expect(t.widget<ChartDetailBox>(box).title, first);

      await finger.up();
      await t.pump(const Duration(seconds: 1));
      expect(box, findsOneWidget);
      expect(line.chartPointInfo, isNotEmpty);
      await t.pump(const Duration(milliseconds: 2100));
      expect(box, findsNothing);

      await env.stop(t);
    });

    testWidgets('sesudah di-zoom, geseran memindahkan chart dan kotaknya hilang', (t) async {
      final _Env env = _Env();
      await env.start(t);
      final Offset center = t.getCenter(find.byType(SfCartesianChart));
      Future<void> drag(List<TestGesture> fingers, List<double> dx) async {
        for (int i = 0; i < 20; i++) {
          for (int f = 0; f < fingers.length; f++) {
            await fingers[f].moveBy(Offset(dx[f], 0));
          }
          await t.pump(const Duration(milliseconds: 16));
        }
      }

      final List<String> all = _axisLabels(t);
      final List<TestGesture> pinch = <TestGesture>[
        await t.startGesture(center - const Offset(20, 0), pointer: 1),
        await t.startGesture(center + const Offset(20, 0), pointer: 2),
      ];
      await drag(pinch, <double>[-4, 4]);
      for (final TestGesture f in pinch) {
        await f.up();
      }
      await t.pump(const Duration(seconds: 4));
      await _frames(t);
      final List<String> zoomed = _axisLabels(t);
      expect(zoomed.first.compareTo(all.first), greaterThan(0), reason: 'chart membesar');

      final TestGesture finger = await t.startGesture(center);
      await t.pump(const Duration(milliseconds: 100));
      expect(box, findsOneWidget);
      await drag(<TestGesture>[finger], <double>[4]);
      expect(_axisLabels(t).first.compareTo(zoomed.first), lessThan(0), reason: 'chart bergeser ke jam lebih awal');
      expect(box, findsNothing);
      await finger.up();

      await env.stop(t);
    });

    testWidgets('warna Chg: hijau naik, merah turun', (t) async {
      final _Env env = _Env();
      await env.start(t);
      Color? chg() => t.widget<ChartDetailBox>(box).rows.last.valueColor;
      final MarketColors market = AppTheme.light.extension<MarketColors>()!;

      env.ticks();
      await _frames(t);
      await tapChart(t);
      expect(chg(), market.up);

      await t.pump(const Duration(milliseconds: 3100));
      env.ticks(last: 8000);
      await _frames(t);
      await tapChart(t);
      expect(chg(), market.down);
      final Text value = t.widget(find.textContaining('-970'));
      expect(value.style?.color, market.down);

      await env.stop(t);
    });

    testWidgets('ganti bentuk chart selagi kotaknya tampil: langsung berganti', (t) async {
      final _Env env = _Env();
      await env.start(t);
      await tapChart(t);
      expect(box, findsOneWidget);

      await t.tap(find.byIcon(Icons.candlestick_chart));
      await t.pump();
      expect(box, findsNothing);
      expect(chart(t).series.single, isA<CandleSeries<Ohlc, DateTime>>());

      await env.stop(t);
    });
  });

  testWidgets('putus: "Menyambung ulang…", lalu data terakhir, di IHSG dan Watchlist', (t) async {
    final _Env env = _Env();
    env.api.watchlist = <StockListItem>[
      StockListItem(ticker: 'BBCA', companyName: 'Bank Central Asia', lastPrice: 6000),
    ];
    await env.start(t);

    expect(env.open(), hasLength(2));
    env.ticks();
    await _frames(t);
    expect(find.textContaining('data Sel, 8 Des'), findsNWidgets(2));
    expect(find.byIcon(Icons.sync_problem), findsNothing);

    for (final FakeWebSocket s in env.open()) {
      s.serverClose();
    }
    await t.pump(const Duration(seconds: 6));
    expect(find.text('Menyambung ulang…'), findsNWidgets(2));

    await t.pump(const Duration(seconds: 25));
    expect(find.text('Data terakhir Sel, 8 Des'), findsNWidgets(2));
    expect(find.byIcon(Icons.sync_problem), findsNWidgets(2));
    expect(find.text('Menyambung ulang…'), findsNothing);

    // Tersambung lagi: kembali ke label biasa.
    while (env.open().length < 2) {
      await t.pump(const Duration(seconds: 1));
    }
    env.ticks();
    await _frames(t);
    expect(find.textContaining('data Sel, 8 Des'), findsNWidgets(2));
    expect(find.byIcon(Icons.sync_problem), findsNothing);

    await env.stop(t);
  });
}
