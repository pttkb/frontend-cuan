import 'dart:typed_data';

import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/data/model/foreign_flow.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Server tiruan: satu jawaban untuk semua permintaan.
class _Reply implements HttpClientAdapter {
  _Reply(this.body, {this.status = 200, this.headers = const <String, List<String>>{}});

  final String body;
  final int status;
  final Map<String, List<String>> headers;

  /// Permintaan terakhir yang diterima, untuk memeriksa jalur dan query.
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    return ResponseBody.fromString(
      body,
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
        ...headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

StocksService _service(_Reply reply) =>
    StocksService.withDio(Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = reply);

const String candles =
    '[{"ts":"2026-12-08T10:15:00+07:00","open":1,"high":2,"low":1,"close":2,"volume":3}]';
const String chart = '{"candles":[{"time":1796699700,"open":1,"high":2,"low":1,"close":2,"volume":3}]}';
const Map<String, List<String>> asOf = <String, List<String>>{
  'x-data-as-of': <String>['2026-12-08T10:20:00+07:00'],
};
const String flowSeries =
    '{"ticker":"BBCA","last_day":"2026-12-10","as_of":"2026-12-10T19:31:00+07:00","rows":['
    '{"date":"2026-12-09","net":-51965312500.0,"close":null},'
    '{"date":"2026-12-10","net":224085987500,"close":6025.0}],'
    '"candles":[{"date":"2026-12-10","open":5875.0,"high":6050,"low":5850.0,"close":6025.0}]}';
const String flowDay =
    '{"date":"2026-12-10","foreign_buy":454182872500.0,"foreign_sell":230096885000.0,'
    '"net":224085987500.0,"foreign_pct":61.09,"domestic_pct":38.91,"net_lot":374241.0,'
    '"net_freq":7057,"avg_buy":5986.53,"avg_sell":5985.34,"foreign_buy_volume":75867500.0,'
    '"foreign_sell_volume":38443400.0,"domestic_buy_volume":20000000.0,"domestic_sell_volume":57424100.0,'
    '"domestic_buy":105916262500.0,"domestic_sell":330002250000.0}';
const String flowDayEmpty =
    '{"date":"2026-12-09","foreign_buy":null,"foreign_sell":null,"net":null,"foreign_pct":null,'
    '"domestic_pct":null,"net_lot":null,"net_freq":null,"avg_buy":null,"avg_sell":null}';

void main() {
  test('getCandlePayload: candle dan jam data dari header', () async {
    final CandlePayload s =
        await _service(_Reply(candles, headers: asOf)).getCandlePayload('BBCA', interval: '15m');
    expect(s.candles.single.close, 2);
    expect(s.asOf, DateTime.utc(2026, 12, 8, 3, 20));
  });

  test('getCandlePayload: tanpa header -> asOf null', () async {
    final CandlePayload s = await _service(_Reply(candles)).getCandlePayload('BBCA');
    expect(s.candles, hasLength(1));
    expect(s.asOf, isNull);
  });

  test('getCandlePayload: 404 -> kosong, error lain diteruskan', () async {
    final CandlePayload s = await _service(_Reply('{}', status: 404)).getCandlePayload('XXXX');
    expect(s.candles, isEmpty);
    expect(s.asOf, isNull);
    await expectLater(
      _service(_Reply('{}', status: 500)).getCandlePayload('BBCA'),
      throwsA(isA<DioException>()),
    );
  });

  test('getStockChartWithIndicators: jam data dari header', () async {
    Future<ChartPayload> load(_Reply reply) => _service(
      reply,
    ).getStockChartWithIndicators(ticker: 'BBCA', interval: '15m', limit: 10);

    expect((await load(_Reply(chart, headers: asOf))).asOf, DateTime.utc(2026, 12, 8, 3, 20));
    final ChartPayload plain = await load(_Reply(chart));
    expect(plain.asOf, isNull);
    expect(plain.candles.single.close, 2);
  });

  test('fetchForeignFlow: seri net asing, tanggal apa adanya, jam tarik jadi UTC', () async {
    final _Reply reply = _Reply(flowSeries);
    final ForeignFlowSeries s = await _service(reply).fetchForeignFlow('BBCA');

    expect(reply.last!.path, '/stocks/BBCA/foreign-flow');
    expect(s.ticker, 'BBCA');
    expect(s.lastDay, DateTime(2026, 12, 10));
    expect(s.asOf, DateTime.utc(2026, 12, 10, 12, 31));
    expect(s.rows, hasLength(2));
    expect(s.rows.first.date, DateTime(2026, 12, 9));
    expect(s.rows.first.net, -51965312500);
    expect(s.rows.first.close, isNull);
    expect(s.rows.last.date, DateTime(2026, 12, 10));
    expect(s.rows.last.net, 224085987500); // bilangan bulat di JSON tetap terbaca
    expect(s.rows.last.close, 6025);
    final ForeignFlowCandle candle = s.candles.single;
    expect(candle.date, DateTime(2026, 12, 10));
    expect((candle.open, candle.high, candle.low, candle.close), (5875, 6050, 5850, 6025));
  });

  test('fetchForeignFlow: seri kosong dan jam tarik tanpa zona', () async {
    // Dibuka Jumat pagi: jam tariknya 11 Des, hari bursa terakhir yang final tetap 10 Des.
    final ForeignFlowSeries s = await _service(
      _Reply('{"ticker":"LMSH","last_day":"2026-12-10","as_of":"2026-12-11T09:05:00","rows":[]}'),
    ).fetchForeignFlow('LMSH');

    expect(s.rows, isEmpty);
    expect(s.candles, isEmpty); // server lama belum mengirimnya
    expect(s.lastDay, DateTime(2026, 12, 10));
    expect(s.asOf, isNull); // tanpa zona jamnya tidak bisa dipastikan
  });

  test('fetchForeignFlowDay: rincian satu tanggal', () async {
    final _Reply reply = _Reply(flowDay);
    final ForeignFlowDay d = await _service(reply).fetchForeignFlowDay('BBCA', DateTime(2026, 12, 10));

    expect(reply.last!.path, '/stocks/BBCA/foreign-flow/day');
    expect(reply.last!.queryParameters, <String, dynamic>{'date': '2026-12-10'});
    expect(d.date, DateTime(2026, 12, 10));
    expect(d.foreignBuy, 454182872500);
    expect(d.foreignSell, 230096885000);
    expect(d.net, 224085987500);
    expect(d.foreignPct, 61.09);
    expect(d.domesticPct, 38.91);
    expect(d.netLot, 374241);
    expect(d.netFreq, 7057);
    expect(d.avgBuy, 5986.53);
    expect(d.avgSell, 5985.34);
    expect(d.hasDetail, isTrue);
    final ForeignFlowSplit v = d.volume!;
    expect(v.foreignBuy, 75867500);
    expect(v.foreignSell, 38443400);
    expect(v.domesticBuy, 20000000);
    expect(v.domesticSell, 57424100);
    final ForeignFlowSplit rp = d.value!;
    expect(rp.foreignBuy, 454182872500);
    expect(rp.foreignSell, 230096885000);
    expect(rp.domesticBuy, 105916262500);
    expect(rp.domesticSell, 330002250000);
  });

  test('fetchForeignFlowBuySell: banyak tanggal dalam satu permintaan, null tetap null', () async {
    final _Reply reply = _Reply(
      '[{"date":"2026-12-10","foreign_buy":454182872500.0,"foreign_sell":230096885000.0},'
      '{"date":"2026-12-09","foreign_buy":null,"foreign_sell":null}]',
    );
    final List<ForeignFlowDay> got = await _service(
      reply,
    ).fetchForeignFlowBuySell('BBCA', <DateTime>[DateTime(2026, 12, 10), DateTime(2026, 12, 9)]);

    expect(reply.last!.path, '/stocks/BBCA/foreign-flow/days');
    expect(reply.last!.uri.query, 'dates=2026-12-10&dates=2026-12-09');
    expect(got.map((ForeignFlowDay d) => d.date), <DateTime>[DateTime(2026, 12, 10), DateTime(2026, 12, 9)]);
    expect(got.first.foreignBuy, 454182872500);
    expect(got.first.foreignSell, 230096885000);
    expect(got.last.foreignBuy, isNull);
    expect(got.last.hasDetail, isFalse);
  });

  test('fetchForeignFlowDay: tanpa persen (ringkasan semua investor gagal) tetap punya rincian', () async {
    final ForeignFlowDay d = await _service(
      _Reply(
        '{"date":"2026-12-10","foreign_buy":454182872500.0,"foreign_sell":230096885000.0,'
        '"net":224085987500.0,"foreign_pct":null,"domestic_pct":null,"net_lot":374241.0,'
        '"net_freq":7057,"avg_buy":5986.53,"avg_sell":5985.34}',
      ),
    ).fetchForeignFlowDay('BBCA', DateTime(2026, 12, 10));

    expect(d.hasDetail, isTrue);
    expect(d.foreignPct, isNull);
    expect(d.domesticPct, isNull);
    expect(d.net, 224085987500);
    expect(d.value, isNull);
    expect(d.volume, isNull); // server lama, atau ringkasan semua investor gagal
  });

  test('fetchForeignFlowDay: tanggal dikirim yyyy-MM-dd, jamnya diabaikan', () async {
    final _Reply reply = _Reply(flowDayEmpty);
    await _service(reply).fetchForeignFlowDay('BBCA', DateTime(2026, 3, 5, 23, 59));

    expect(reply.last!.queryParameters, <String, dynamic>{'date': '2026-03-05'});
  });

  test('fetchForeignFlowDay: semua angka null -> tanpa rincian', () async {
    final ForeignFlowDay d = await _service(
      _Reply(flowDayEmpty),
    ).fetchForeignFlowDay('BBCA', DateTime(2026, 12, 9));

    expect(d.date, DateTime(2026, 12, 9));
    expect(d.hasDetail, isFalse);
    expect(d.foreignPct, isNull);
    expect(d.netFreq, isNull);
  });

  test('foreign flow: 429 dan 500 diteruskan, bukan dijadikan data kosong', () async {
    for (final int status in <int>[429, 500, 503]) {
      await expectLater(
        _service(_Reply('{"detail":"x"}', status: status)).fetchForeignFlow('BBCA'),
        throwsA(isA<DioException>()),
        reason: 'seri $status',
      );
      await expectLater(
        _service(
          _Reply('{"detail":"x"}', status: status),
        ).fetchForeignFlowDay('BBCA', DateTime(2026, 12, 10)),
        throwsA(isA<DioException>()),
        reason: 'rincian $status',
      );
    }
  });
}
