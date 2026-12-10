import 'dart:async';

import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/dividend_item.dart';
import 'package:cuan_app/data/model/key_stats_latest.dart';
import 'package:cuan_app/data/model/ratio_item.dart';
import 'package:cuan_app/data/model/stock_detail.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/providers/stock_detail_provider.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_web_socket.dart';

/// Candle harian terakhir Selasa 9 Des 2025; candle 15m terakhirnya mulai 10:15 WIB hari itu.
class _FakeStocks implements StocksService {
  /// Jam data candle menitan diambil backend (header X-Data-As-Of).
  DateTime? asOf;
  final List<String> candleRequests = <String>[];

  /// Candle gagal dimuat.
  bool candlesDown = false;

  /// Data sahamnya gagal dimuat (candle tetap bisa).
  bool detailDown = false;

  /// Diisi: `loadAll` menggantung sampai ini selesai.
  Completer<void>? hold;

  @override
  Future<StockDetail> getDetail(String ticker) async {
    if (detailDown) throw Exception('offline');
    return StockDetail(ticker: ticker, companyName: ticker, lastPrice: 1000, prevClose: 990);
  }

  @override
  Future<CandlePayload> getCandlePayload(String ticker,
      {String interval = '1d', int limit = 300}) async {
    candleRequests.add('$ticker:$interval');
    if (candlesDown) throw Exception('offline');
    final bool minutes = interval.endsWith('m');
    return CandlePayload(
      <CandleItem>[
        CandleItem(ts: DateTime.utc(2025, 12, 8), open: 980, high: 995, low: 975, close: 990),
        CandleItem(
          ts: minutes ? DateTime.parse('2025-12-09T10:15:00+07:00') : DateTime.utc(2025, 12, 9),
          open: 990,
          high: 1005,
          low: 985,
          close: 1000,
        ),
      ],
      asOf: minutes ? asOf : null,
    );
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
  Future<List<dynamic>> getEarningsMatrix(String ticker) async {
    await hold?.future;
    return <dynamic>[];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String tick(String sym, num last, String date, String? asOf) =>
    '{"type":"tick","data":{"$sym":{"symbol":"$sym","last":$last,'
    '"change_point":${last - 990},"change_pct":1.0,"date":"$date",'
    '"as_of":${asOf == null ? 'null' : '"$asOf"'}}}}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeConnector connect;
  late _FakeStocks api;
  late StockDetailProvider p;

  // Dua halaman detail yang memakai provider ini.
  final Object page = Object();
  final Object other = Object();

  setUp(() {
    connect = FakeConnector();
    api = _FakeStocks();
    p = StockDetailProvider(
      api,
      openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
    );
  });

  tearDown(() => p.dispose());

  test('tick saham aktif -> harga, cap, status; candle 1D hari ini ikut harga', () async {
    await p.loadAll('BBCA', candleInterval: '1d');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA', owner: page);
    expect(connect.last.uri.queryParameters['symbols'], 'BBCA');
    connect.last.accept();
    await pumpEventQueue();
    expect(p.liveStatus, LiveStatus.connected);

    connect.last.serverSend(tick('BBCA', 1010, '2025-12-09', '2025-12-09T10:30:00+07:00'));
    await pumpEventQueue();
    expect(p.liveLast, 1010);
    expect(p.liveStamp,
        PriceStamp(date: DateTime.utc(2025, 12, 9), asOf: DateTime.utc(2025, 12, 9, 3, 30)));
    final CandleItem last = p.chartCandles.last;
    expect(last.close, 1010);
    expect(last.high, 1010);
    expect(last.low, 985);
    expect(p.chartCandles.first.close, 990, reason: 'candle lain tidak diubah');
    expect(p.candles.last.close, 1000, reason: 'data asli tetap');

    connect.last.serverSend(tick('BBCA', 970, '2025-12-09', null));
    await pumpEventQueue();
    expect(p.chartCandles.last.low, 970);
    expect(p.chartCandles.last.high, 1005);
  });

  test('tanggal tick beda dengan candle terakhir -> chart tidak diubah', () async {
    await p.loadAll('BBCA', candleInterval: '1d');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA', owner: page);
    connect.last.accept();
    connect.last.serverSend(tick('BBCA', 1010, '2025-12-10', null));
    await pumpEventQueue();
    expect(p.liveLast, 1010);
    expect(p.chartCandles.last.close, 1000);
  });

  test('candle 1m: tick tanpa as_of tidak menambal bar menit', () async {
    await p.loadAll('BBCA', candleInterval: '1m');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA', owner: page);
    connect.last.accept();
    connect.last.serverSend(tick('BBCA', 1010, '2025-12-09', null));
    await pumpEventQueue();
    expect(p.chartCandles.last.close, 1000);
  });

  group('candle 15m yang ditarik backend pukul 10:20', () {
    Future<double?> closeAfterTick(String asOf) async {
      p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA', owner: page);
      connect.last.accept();
      connect.last.serverSend(tick('BBCA', 1010, '2025-12-09', '2025-12-09T$asOf:00+07:00'));
      await pumpEventQueue();
      expect(p.liveLast, 1010);
      return p.chartCandles.last.close;
    }

    setUp(() => api.asOf = DateTime.parse('2025-12-09T10:20:00+07:00'));

    test('harga 10:18 lebih tua: candle tidak ditimpa', () async {
      await p.loadAll('BBCA', candleInterval: '15m');
      expect(p.candlesAsOf, DateTime.utc(2025, 12, 9, 3, 20));
      expect(await closeAfterTick('10:18'), 1000);
    });

    test('harga 10:20 (sama atau lebih baru): candle mengikuti harga', () async {
      await p.loadAll('BBCA', candleInterval: '15m');
      expect(await closeAfterTick('10:20'), 1010);
    });

    test('candle dimuat lewat ganti timeframe: aturan yang sama', () async {
      await p.loadAll('BBCA', candleInterval: '1d');
      expect(p.candlesAsOf, isNull);
      await p.fetchCandles('15m');
      expect(p.candlesAsOf, DateTime.utc(2025, 12, 9, 3, 20));
      expect(await closeAfterTick('10:18'), 1000);
    });

    test('backend tidak mengirim jamnya: harga 10:18 tetap dipakai seperti dulu', () async {
      api.asOf = null;
      await p.loadAll('BBCA', candleInterval: '15m');
      expect(await closeAfterTick('10:18'), 1010);
    });

    test('pindah saham: jam candle saham lama dibuang', () async {
      await p.loadAll('BBCA', candleInterval: '15m');
      final Future<void> other = p.loadAll('TLKM', candleInterval: '1d');
      expect(p.candlesAsOf, isNull);
      await other;
    });

    test('Key Statistics (tanpa candle) tidak mengubah candle dan jamnya', () async {
      await p.loadAll('BBCA', candleInterval: '15m');
      final List<CandleItem> before = p.candles;
      await p.loadAll('BBCA', withCandles: false);
      expect(p.candles, same(before));
      expect(p.candlesAsOf, DateTime.utc(2025, 12, 9, 3, 20));
      expect(api.candleRequests, <String>['BBCA:15m']);
    });

    test('ganti timeframe selesai selagi Key Statistics memuat: candle barunya tetap', () async {
      await p.loadAll('BBCA', candleInterval: '1d');
      api.hold = Completer<void>();
      final Future<void> keyStats = p.loadAll('BBCA', withCandles: false);
      await p.fetchCandles('15m');
      final List<CandleItem> minutes = p.candles;
      api.hold!.complete();
      await keyStats;
      expect(p.candles, same(minutes));
    });
  });

  test('ganti timeframe selesai selagi seluruh data dimuat ulang: candle barunya tetap', () async {
    await p.loadAll('BBCA', candleInterval: '1d');
    api.hold = Completer<void>();
    final Future<void> reload = p.loadAll('BBCA', candleInterval: '1d');
    await p.fetchCandles('15m');
    final List<CandleItem> minutes = p.candles;
    api.hold!.complete();
    await reload;
    expect(p.candles, same(minutes));
  });

  test('ganti timeframe gagal, lalu berhasil: tanda gagalnya hilang', () async {
    await p.loadAll('BBCA', candleInterval: '1d');
    api.candlesDown = true;
    await p.fetchCandles('15m');
    expect(p.error, isNotNull);
    api.candlesDown = false;
    await p.fetchCandles('5m');
    expect(p.error, isNull);
  });

  test('ganti timeframe gagal: candle timeframe lama dibuang', () async {
    api.asOf = DateTime.utc(2025, 12, 9, 3, 20);
    await p.loadAll('BBCA', candleInterval: '15m');
    expect(p.candles, isNotEmpty);
    expect(p.candlesAsOf, isNotNull);
    api.candlesDown = true;
    await p.fetchCandles('5m');
    expect(p.candles, isEmpty);
    expect(p.candlesAsOf, isNull);
  });

  test('timeframe yang sama dimuat ulang tapi gagal: candle-nya tetap', () async {
    await p.loadAll('BBCA', candleInterval: '1d');
    final List<CandleItem> daily = p.candles;
    api.candlesDown = true;
    await p.fetchCandles('1d');
    expect(p.candles, same(daily));
    expect(p.error, isNotNull);
  });

  group('seluruh data dimuat ulang tapi gagal', () {
    test('untuk timeframe lain (halaman dibuka ulang): candle kunjungan lama dibuang', () async {
      await p.loadAll('BBCA', candleInterval: '15m');
      api.candlesDown = true;
      await p.loadAll('BBCA', candleInterval: '1d');
      expect(p.candles, isEmpty);
    });

    test('untuk timeframe yang sama: candle-nya tetap', () async {
      await p.loadAll('BBCA', candleInterval: '15m');
      final List<CandleItem> minutes = p.candles;
      api.candlesDown = true;
      await p.loadAll('BBCA', candleInterval: '15m');
      expect(p.candles, same(minutes));
    });

    test('dari Key Statistics (tanpa candle): candle detail saham tetap', () async {
      await p.loadAll('BBCA', candleInterval: '15m');
      final List<CandleItem> minutes = p.candles;
      api.detailDown = true;
      await p.loadAll('BBCA', withCandles: false);
      expect(p.error, isNotNull);
      expect(p.candles, same(minutes));
    });

    test('timeframe sudah diganti selagi memuat: candle barunya tetap', () async {
      await p.loadAll('BBCA', candleInterval: '1d');
      api
        ..detailDown = true
        ..hold = Completer<void>();
      final Future<void> reload = p.loadAll('BBCA', candleInterval: '1d');
      await p.fetchCandles('15m');
      final List<CandleItem> minutes = p.candles;
      api.hold!.complete();
      await reload;
      expect(p.error, isNotNull);
      expect(p.candles, same(minutes));
    });
  });

  /// BBCA dibuka dan menerima harga 1010.
  Future<FakeWebSocket> openBbcaWithPrice() async {
    await p.loadAll('BBCA', candleInterval: '1d');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA', owner: page);
    final FakeWebSocket socket = connect.last;
    socket.accept();
    socket.serverSend(tick('BBCA', 1010, '2025-12-09', '2025-12-09T10:00:00+07:00'));
    await pumpEventQueue();
    expect(p.liveLast, 1010);
    expect(p.liveStamp, isNotNull);
    return socket;
  }

  test('buka ulang saham yang sama: harga lama dibuang sampai harga baru datang', () async {
    await openBbcaWithPrice();
    p.stopLive(owner: page);

    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA', owner: page);
    expect(connect.sockets.length, 2);
    expect(p.liveLast, isNull);
    expect(p.liveStamp, isNull);
    expect(p.chartCandles.last.close, 1000);

    connect.last.accept();
    connect.last.serverSend(tick('BBCA', 1020, '2025-12-09', '2025-12-09T10:05:00+07:00'));
    await pumpEventQueue();
    expect(p.liveLast, 1020);
  });

  test('halaman dibuka ulang: harga kunjungan lama hilang sejak awal, isi lain tetap', () async {
    await openBbcaWithPrice();
    p.stopLive(owner: page);

    p.beginVisit('BBCA');
    expect(p.liveLast, isNull);
    expect(p.liveChangePoint, isNull);
    expect(p.liveChangePct, isNull);
    expect(p.liveStamp, isNull);
    expect(p.detail!.lastPrice, isNull);
    expect(p.detail!.companyName, 'BBCA');
    expect(p.detail!.prevClose, 990);

    await p.loadAll('BBCA', candleInterval: '1d');
    expect(p.detail!.lastPrice, 1000);
  });

  test('saham yang sama selagi koneksinya terbuka: koneksi dan harga dipakai bersama', () async {
    await openBbcaWithPrice();
    p.beginVisit('bbca');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA', owner: page);
    expect(connect.sockets.length, 1);
    expect(p.liveLast, 1010);
    expect(p.liveStamp, isNotNull);
    expect(p.detail!.lastPrice, 1010);
  });

  test('halaman kedua saham yang sama: koneksi baru ditutup saat halaman kedua ditutup', () async {
    final FakeWebSocket socket = await openBbcaWithPrice();
    p.beginVisit('BBCA');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA', owner: other);
    p.stopLive(owner: page);
    expect(socket.closedByClient, isFalse);
    p.stopLive(owner: other);
    expect(socket.closedByClient, isTrue);
  });

  test('saham lain dibuka selagi koneksi saham pertama terbuka: harga lama hilang', () async {
    await openBbcaWithPrice();
    p.beginVisit('TLKM');
    expect(p.liveLast, isNull);
    expect(p.liveStamp, isNull);
  });

  test('pindah saham lewat startLive saja: harga saham lama dibuang', () async {
    await openBbcaWithPrice();
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'TLKM', owner: other);
    expect(p.liveLast, isNull);
    expect(p.liveStamp, isNull);
  });

  test('pindah A -> B: socket A ditutup, tick/status A tidak dipakai di B', () async {
    final FakeWebSocket a = await openBbcaWithPrice();

    await p.loadAll('TLKM', candleInterval: '1d');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'TLKM', owner: other);
    final FakeWebSocket b = connect.last;
    expect(a.closedByClient, isTrue);
    expect(p.liveStatus, LiveStatus.connecting);
    expect(p.liveStamp, isNull);

    // Socket A sudah ditutup: tidak ada lagi pesan/status darinya yang sampai.
    await pumpEventQueue();
    expect(p.liveLast, isNull);
    expect(p.liveStamp, isNull);
    expect(p.liveStatus, LiveStatus.connecting);

    // Halaman A dibuang setelah halaman B membuka koneksinya: koneksi B tetap
    p.stopLive(owner: page);
    expect(b.closedByClient, isFalse);
    b.accept();
    b.serverSend(tick('TLKM', 3000, '2025-12-09', null));
    await pumpEventQueue();
    expect(p.liveStatus, LiveStatus.connected);
    expect(p.liveLast, 3000);
  });
}
