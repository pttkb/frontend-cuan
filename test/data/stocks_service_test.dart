import 'dart:typed_data';

import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Server tiruan: satu jawaban untuk semua permintaan.
class _Reply implements HttpClientAdapter {
  _Reply(this.body, {this.status = 200, this.headers = const <String, List<String>>{}});

  final String body;
  final int status;
  final Map<String, List<String>> headers;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    body,
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      ...headers,
    },
  );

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
}
