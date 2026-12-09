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

/// Candle harian terakhir Selasa 9 Des 2025 (komponen jam = WIB, seperti dari backend).
class _FakeStocks implements StocksService {
  @override
  Future<StockDetail> getDetail(String ticker) async =>
      StockDetail(ticker: ticker, companyName: ticker, lastPrice: 1000, prevClose: 990);

  @override
  Future<List<CandleItem>> getCandles(String ticker,
          {String interval = '1d', int limit = 300}) async =>
      <CandleItem>[
        CandleItem(ts: DateTime.utc(2025, 12, 8), open: 980, high: 995, low: 975, close: 990),
        CandleItem(ts: DateTime.utc(2025, 12, 9), open: 990, high: 1005, low: 985, close: 1000),
      ];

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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String tick(String sym, num last, String date, String? asOf) =>
    '{"type":"tick","data":{"$sym":{"symbol":"$sym","last":$last,'
    '"change_point":${last - 990},"change_pct":1.0,"date":"$date",'
    '"as_of":${asOf == null ? 'null' : '"$asOf"'}}}}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeConnector connect;
  late StockDetailProvider p;

  setUp(() {
    connect = FakeConnector();
    p = StockDetailProvider(
      _FakeStocks(),
      openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
    );
  });

  tearDown(() => p.dispose());

  test('tick saham aktif -> harga, cap, status; candle 1D hari ini ikut harga', () async {
    await p.loadAll('BBCA', candleInterval: '1d');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA');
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
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA');
    connect.last.accept();
    connect.last.serverSend(tick('BBCA', 1010, '2025-12-10', null));
    await pumpEventQueue();
    expect(p.liveLast, 1010);
    expect(p.chartCandles.last.close, 1000);
  });

  test('candle 1m: tick tanpa as_of tidak menambal bar menit', () async {
    await p.loadAll('BBCA', candleInterval: '1m');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA');
    connect.last.accept();
    connect.last.serverSend(tick('BBCA', 1010, '2025-12-09', null));
    await pumpEventQueue();
    expect(p.chartCandles.last.close, 1000);
  });

  test('pindah A -> B: socket A ditutup, tick/status A tidak dipakai di B', () async {
    await p.loadAll('BBCA', candleInterval: '1d');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'BBCA');
    final FakeWebSocket a = connect.last;
    a.accept();
    await pumpEventQueue();

    await p.loadAll('TLKM', candleInterval: '1d');
    p.startLive(wsBaseUrl: 'ws://x', symbol: 'TLKM');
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
    p.stopLive(symbol: 'BBCA');
    expect(b.closedByClient, isFalse);
    b.accept();
    b.serverSend(tick('TLKM', 3000, '2025-12-09', null));
    await pumpEventQueue();
    expect(p.liveStatus, LiveStatus.connected);
    expect(p.liveLast, 3000);
  });
}
