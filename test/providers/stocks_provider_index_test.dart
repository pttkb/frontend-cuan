import 'dart:async';

import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/data/model/chart_timeframe.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/home_page.dart' show Ohlc;
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeStocksService implements StocksService {
  int calls = 0;
  Object? failWith;
  List<Ohlc> bars = const [];

  @override
  Future<ChartPayload> getIhsgChartWithIndicators({
    String interval = '1d',
    int limit = 60,
  }) async {
    calls++;
    if (failWith != null) throw failWith!;
    return ChartPayload(candles: List.of(bars));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Setiap permintaan menunggu sampai dijawab manual (urutan jawaban bisa diacak).
class _GatedStocksService implements StocksService {
  final List<String> requests = <String>[];
  final Map<String, Completer<ChartPayload>> _pending = <String, Completer<ChartPayload>>{};

  @override
  Future<ChartPayload> getIhsgChartWithIndicators({
    String interval = '1d',
    int limit = 60,
  }) {
    final String key = '$interval/$limit';
    requests.add(key);
    return (_pending[key] = Completer<ChartPayload>()).future;
  }

  /// Jawab permintaan [key] dengan satu bar ber-close [close].
  void respond(String key, double close) => _pending.remove(key)!.complete(
    ChartPayload(
      candles: <Ohlc>[
        Ohlc(time: DateTime.utc(2025, 12, 9, 3), open: close, high: close, low: close, close: close, volume: 1),
      ],
    ),
  );

  /// Payload tanpa candle tidak disimpan di cache: permintaan berikutnya ke backend lagi.
  void respondEmpty(String key) =>
      _pending.remove(key)!.complete(const ChartPayload(candles: <Ohlc>[]));

  void fail(String key) => _pending.remove(key)!.completeError(Exception('timeout'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthService implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Candle 1 menit hari ini (UTC; di WIB tanggalnya sama dengan UTC untuk jam 03:00-10:00 UTC).
List<Ohlc> _minutes(int count, {double base = 5140}) => List.generate(
  count,
  (i) => Ohlc(
    time: DateTime.utc(2026, 10, 29, 6, i),
    open: base,
    high: base + 1,
    low: base - 1,
    close: base + i,
    volume: 10,
  ),
);

void main() {
  late _FakeStocksService svc;
  late StocksProvider p;

  setUp(() {
    svc = _FakeStocksService()..bars = _minutes(5);
    p = StocksProvider(svc, _FakeAuthService());
  });

  test(
    'isIndexStale: belum pernah dimuat dianggap basi, sesudah dimuat segar',
    () async {
      expect(p.isIndexStale(const Duration(seconds: 60)), isTrue);
      await p.fetchIndexCandles();
      expect(p.isIndexStale(const Duration(seconds: 60)), isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(p.isIndexStale(const Duration(milliseconds: 1)), isTrue);
    },
  );

  test('refreshIndexQuietly menambah candle baru TANPA spinner', () async {
    await p.fetchIndexCandles();
    expect(p.ihsgCandles.length, 5);

    final spinner = <bool>[];
    p.addListener(() => spinner.add(p.loadingIndex));
    svc.bars = _minutes(8); // 3 menit baru
    await p.refreshIndexQuietly();

    expect(p.ihsgCandles.length, 8);
    expect(p.ihsgChartPayload!.candles.length, 8);
    expect(spinner, isNotEmpty);
    expect(
      spinner.any((s) => s),
      isFalse,
      reason: 'loadingIndex tidak boleh menyala',
    );
    expect(p.errIndex, isNull);
  });

  test('refresh gagal: grafik lama tetap ada, tidak ada pesan error', () async {
    await p.fetchIndexCandles();
    svc.failWith = Exception('timeout');
    await p.refreshIndexQuietly();
    expect(p.ihsgCandles.length, 5);
    expect(p.errIndex, isNull);
    expect(p.loadingIndex, isFalse);
  });

  test(
    'di luar chip 1D tidak memanggil server (candle harian ke atas jarang berubah)',
    () async {
      await p.fetchIndexCandles();
      p.indexInterval = '1W';
      final before = svc.calls;
      await p.refreshIndexQuietly();
      expect(svc.calls, before);
    },
  );

  test(
    'fetchIndexCandles memakai data tersimpan kecuali dipaksa (perilaku lama tetap)',
    () async {
      await p.fetchIndexCandles();
      final after1 = svc.calls;
      await p.fetchIndexCandles();
      expect(svc.calls, after1);
      await p.fetchIndexCandles(force: true);
      expect(svc.calls, after1 + 1);
    },
  );

  group('ganti rentang chart', () {
    // 1D = 1m/390, 1W = 1d/5, 1M = 1d/22 (lihat _indexCandleSpec)
    late _GatedStocksService gated;
    late StocksProvider q;

    setUp(() {
      gated = _GatedStocksService();
      q = StocksProvider(gated, _FakeAuthService());
    });

    test('jawaban datang terbalik: yang tampil tetap rentang terakhir', () async {
      final Future<void> d = q.fetchIndexCandles();
      final Future<void> w = q.setIndexInterval('1W');
      final Future<void> m = q.setIndexInterval('1M');
      expect(gated.requests, <String>['1m/390', '1d/5', '1d/22']);

      gated.respond('1d/22', 22);
      await m;
      expect(q.ihsgCandles.single.close, 22);
      expect(q.loadingIndex, isFalse);

      gated.respond('1m/390', 390);
      gated.respond('1d/5', 5);
      await Future.wait(<Future<void>>[d, w]);
      expect(q.indexInterval, '1M');
      expect(q.ihsgCandles.single.close, 22);
      expect(q.ihsgChartPayload!.candles.single.close, 22);
      expect(q.loadingIndex, isFalse);
      expect(q.errIndex, isNull);
    });

    test('refresh diam-diam 1D yang selesai setelah ganti ke 1W dibuang', () async {
      final Future<void> first = q.fetchIndexCandles();
      gated.respond('1m/390', 390);
      await first;

      final Future<void> quiet = q.refreshIndexQuietly();
      final Future<void> w = q.setIndexInterval('1W');
      gated.respond('1d/5', 5);
      await w;
      gated.respond('1m/390', 391);
      await quiet;
      expect(q.indexInterval, '1W');
      expect(q.ihsgCandles.single.close, 5);
    });

    test('ganti rentang gagal: chart kosong + pesan galat, tidak memutar terus', () async {
      final Future<void> first = q.fetchIndexCandles();
      gated.respond('1m/390', 390);
      await first;

      final Future<void> w = q.setIndexInterval('1W');
      expect(q.loadingIndex, isTrue);
      gated.fail('1d/5');
      await w;
      expect(q.ihsgCandles, isEmpty, reason: 'bar 1D tidak boleh tampil di bawah chip 1W');
      expect(q.ihsgChartPayload, isNull);
      expect(q.errIndex, isNotNull);
      expect(q.loadingIndex, isFalse);
    });

    test('ihsgCandlesRange: rentang candle yang tampil, bukan chip yang baru ditekan', () async {
      expect(q.ihsgCandlesRange, '1D', reason: 'belum ada candle');
      final Future<void> first = q.fetchIndexCandles();
      gated.respond('1m/390', 390);
      await first;

      final Future<void> w = q.setIndexInterval('1W');
      expect(q.ihsgCandlesRange, '1D', reason: 'candle 1W belum datang');
      gated.respond('1d/5', 5);
      await w;
      expect(q.ihsgCandlesRange, '1W');

      final Future<void> m = q.setIndexInterval('1M');
      gated.fail('1d/22');
      await m;
      expect(q.ihsgCandlesRange, '1M', reason: 'candle 1W sudah dibuang');
    });

    test('muat ulang rentang yang sama gagal: chart lama tetap + pesan galat', () async {
      final Future<void> first = q.fetchIndexCandles();
      gated.respond('1m/390', 390);
      await first;

      final Future<void> again = q.fetchIndexCandles(force: true);
      gated.fail('1m/390');
      await again;
      expect(q.ihsgCandles.single.close, 390);
      expect(q.errIndex, isNotNull);
    });
  });

  group('chart layar penuh', () {
    // 1D = 1d/480, 15m = 15m/300 (lihat ChartTimeframe)
    late _GatedStocksService gated;
    late StocksProvider q;

    setUp(() {
      gated = _GatedStocksService();
      q = StocksProvider(gated, _FakeAuthService());
    });

    /// Chart harian tampil.
    Future<void> openDaily() async {
      final Future<void> daily = q.fetchTvCandles();
      gated.respond('1d/480', 5288);
      await daily;
    }

    test('selama timeframe baru dimuat, chart-nya masih timeframe lama', () async {
      await openDaily();
      final Future<void> minute = q.setTvTimeframe(ChartTimeframe.minute15);
      expect(q.tvTimeframe, ChartTimeframe.minute15);
      expect(q.tvPayloadTimeframe, ChartTimeframe.day1);
      gated.respond('15m/300', 5290);
      await minute;
      expect(q.tvPayloadTimeframe, ChartTimeframe.minute15);

      await q.setTvTimeframe(ChartTimeframe.day1); // dari cache
      expect(q.tvPayloadTimeframe, ChartTimeframe.day1);
    });

    test('timeframe baru gagal dimuat: chart timeframe lama dibuang', () async {
      await openDaily();
      final Future<void> minute = q.setTvTimeframe(ChartTimeframe.minute15);
      gated.fail('15m/300');
      await minute;
      expect(q.tvChartPayload, isNull);
      expect(q.tvPayloadTimeframe, ChartTimeframe.minute15);
      expect(q.errTv, isNotNull);
      expect(q.loadingTv, isFalse);
    });

    test('timeframe yang sama gagal dimuat ulang: chart-nya tetap', () async {
      final Future<void> daily = q.fetchTvCandles();
      gated.respondEmpty('1d/480');
      await daily;
      final ChartPayload? shown = q.tvChartPayload;
      expect(shown, isNotNull);

      final Future<void> again = q.fetchTvCandles();
      gated.fail('1d/480');
      await again;
      expect(q.tvChartPayload, same(shown));
      expect(q.errTv, isNotNull);
    });
  });
}
