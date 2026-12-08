import 'package:cuan_app/data/core/api_error.dart';
import 'dart:async';

import 'package:cuan_app/controllers/chart_payload_cache.dart';
import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/data/model/chart_timeframe.dart';
import 'package:cuan_app/data/model/dividend_item.dart';
import 'package:cuan_app/data/model/key_stats_latest.dart';
import 'package:cuan_app/data/model/ratio_item.dart';
import 'package:cuan_app/data/model/stock_detail.dart';
import 'package:cuan_app/data/services/live_prices_ws.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:flutter/material.dart';

class StockDetailProvider extends ChangeNotifier {
  final StocksService api;
  StockDetailProvider(this.api);

  bool loading = false;
  String? error;

  StockDetail? detail;
  List<CandleItem> candles = const [];
  KeyStatsLatest? latest;
  List<DividendItem> dividends = const [];
  List<RatioItem> ratios = const [];

  List<dynamic> earningsMatrix = [];

  // State terpisah, JANGAN reuse `candles`/`candleInterval` yang dipakai chart inline
  ChartTimeframe tvTimeframe = ChartTimeframe.defaultTimeframe;
  ChartPayload? tvChartPayload;
  bool loadingTv = false;
  String? errTv;
  String? _tvTicker;
  final ChartPayloadCache _tvCache = ChartPayloadCache();

  /// Ticker yang terakhir diminta. Provider ini dipakai bersama oleh semua
  /// halaman detail, jadi data milik ticker lain harus dibuang (lihat [loadAll]).
  String? _ticker;
  String? get currentTicker => _ticker;

  // Naik setiap ada request baru; respons dengan nomor lama dibuang supaya
  // respons yang datang terlambat tidak menimpa data yang lebih baru.
  int _loadSeq = 0;
  int _candleSeq = 0;

  static bool _sameTicker(String? a, String? b) =>
      a != null && b != null && a.toUpperCase() == b.toUpperCase();

  /// Muat detail, fundamental, dan (kecuali [withCandles] false) candle chart inline.
  ///
  /// [withCandles] false dipakai halaman Key Statistics supaya candle yang sedang
  /// tampil di halaman detail (mis. timeframe 1D) tidak tertimpa candle bawaan 1m.
  Future<void> loadAll(
    String ticker, {
    String candleInterval = '1m',
    int candleLimit = 300,
    bool withCandles = true,
  }) async {
    final seq = ++_loadSeq;
    if (withCandles) _candleSeq++;

    if (!_sameTicker(_ticker, ticker)) {
      // Ticker berganti: jangan biarkan nama, harga, chart ticker lama tampil
      // di bawah ticker baru selama loading (atau selamanya kalau gagal).
      detail = null;
      candles = const [];
      latest = null;
      dividends = const [];
      ratios = const [];
      earningsMatrix = [];
    }
    _ticker = ticker;

    loading = true;
    error = null;
    notifyListeners();

    // reset live per ticker
    liveLast = null;
    liveChangePoint = null;
    liveChangePct = null;
    liveTs = null;

    try {
      final futures = await Future.wait([
        api.getDetail(ticker), // futures[0] (StockDetail)
        withCandles
            ? api.getCandles(
                ticker,
                interval: candleInterval,
                limit: candleLimit,
              )
            : Future.value(candles), // futures[1] (List<CandleItem>)
        // futures[2] (KeyStatsLatest?): error (mis. 404) jadi null. catchError((_) => null)
        // langsung di Future<KeyStatsLatest> akan melempar TypeError & menggagalkan Future.wait.
        api
            .getKeyStatsLatest(ticker)
            .then<KeyStatsLatest?>(
              (KeyStatsLatest value) => value,
              onError: (Object _) => null,
            ),
        api
            .getDividends(ticker, years: 6)
            .catchError(
              (_) => <DividendItem>[],
            ), // futures[3] (List<DividendItem>)
        api
            .getRatios(ticker, period: 'Q', limit: 16)
            .catchError((_) => <RatioItem>[]), // futures[4] (List<RatioItem>)
        api.getEarningsMatrix(ticker).catchError((_) => []),
      ]);
      if (seq != _loadSeq) return; // sudah ada permintaan yang lebih baru

      detail = futures[0] as StockDetail;
      candles = futures[1] as List<CandleItem>;

      // Karena futures[2] bisa me-return null (jika API error 404),
      // kita cast ke nullable KeyStatsLatest?
      latest = futures[2] as KeyStatsLatest?;

      dividends = futures[3] as List<DividendItem>;
      ratios = futures[4] as List<RatioItem>;
      earningsMatrix = futures[5] as List<dynamic>;
    } catch (e) {
      if (seq != _loadSeq) return;
      error = friendlyError(e, fallback: 'Gagal memuat data saham.');
      debugPrint("Error loadAll: $e");
    } finally {
      if (seq == _loadSeq) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> fetchCandles(String interval, {int limit = 300}) async {
    // Pakai ticker yang terakhir diminta, bukan detail!.ticker: detail bisa masih
    // milik ticker sebelumnya kalau timeframe diganti sebelum loadAll selesai.
    final ticker = _ticker;
    if (ticker == null) return;
    final seq = ++_candleSeq;

    loading = true;
    notifyListeners();

    try {
      final result = await api.getCandles(
        ticker,
        interval: interval,
        limit: limit,
      );
      if (seq != _candleSeq || !_sameTicker(ticker, _ticker)) return;
      candles = result;
    } catch (e) {
      if (seq != _candleSeq) return;
      error = friendlyError(e, fallback: 'Gagal memuat data saham.');
    } finally {
      if (seq == _candleSeq) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setTvTimeframe(String ticker, ChartTimeframe timeframe) async {
    if (tvTimeframe == timeframe && _tvTicker == ticker) return;
    tvTimeframe = timeframe;
    await fetchTvCandles(ticker);
  }

  /// Payload dari [_tvCache] kalau masih segar; kalau tidak, ambil dari backend.
  Future<void> fetchTvCandles(String ticker) async {
    final ChartTimeframe timeframe = tvTimeframe;
    // Jangan tampilkan chart emiten sebelumnya selagi emiten baru dimuat.
    if (_tvTicker != ticker) tvChartPayload = null;
    _tvTicker = ticker;

    final ChartPayload? cached = _tvCache.get(ticker, timeframe);
    if (cached != null) {
      tvChartPayload = cached;
      loadingTv = false;
      errTv = null;
      notifyListeners();
      return;
    }

    loadingTv = true;
    errTv = null;
    notifyListeners();
    ChartPayload? payload;
    String? error;
    try {
      payload = await api.getStockChartWithIndicators(
        ticker: ticker,
        interval: timeframe.apiInterval,
        limit: timeframe.limit,
      );
      _tvCache.put(ticker, timeframe, payload);
    } catch (e) {
      error = friendlyError(e, fallback: 'Gagal memuat chart.');
    }
    // User sudah pindah timeframe/emiten: hasil ini cukup masuk cache.
    if (ticker != _tvTicker || timeframe != tvTimeframe) return;
    tvChartPayload = payload ?? tvChartPayload;
    errTv = error;
    loadingTv = false;
    notifyListeners();
  }

  // ===================== LIVE WS (1 ticker) =====================
  LivePricesWS? _ws;
  StreamSubscription? _wsSub;
  String? _wsSymbol;

  double? liveLast;
  double? liveChangePoint;
  double? liveChangePct;
  DateTime? liveTs;

  void startLive({required String wsBaseUrl, required String symbol}) {
    final sym = symbol.trim().toUpperCase();
    if (sym.isEmpty) return;

    // Jangan dobel koneksi kalau masih symbol yang sama
    if (_ws != null && _wsSymbol == sym) return;

    stopLive(); // tutup koneksi lama bila ada

    _wsSymbol = sym;
    final uri = Uri.parse('$wsBaseUrl/ws/prices?symbols=$sym');

    _ws = LivePricesWS()..connect(uri);

    _wsSub = _ws!.stream.listen((msg) {
      final type = msg['type'];

      if (type == 'error') {
        // ignore: avoid_print
        print('DETAIL WS ERROR: ${msg['message']}');
        return;
      }

      if (type != 'tick') return;

      final data = msg['data'];
      if (data is! Map) return;

      final rowAny = data[sym];
      if (rowAny is! Map) return;

      final row = Map<String, dynamic>.from(rowAny);

      liveLast = (row['last'] as num?)?.toDouble();
      liveChangePoint = (row['change_point'] as num?)?.toDouble();
      liveChangePct = (row['change_pct'] as num?)?.toDouble();

      // optional: kalau backend ngirim date/ts
      final d = row['date']?.toString();
      if (d != null) liveTs = DateTime.tryParse(d);

      // Patch ke model detail biar UI yang pakai detail juga ikut hidup
      if (detail != null && liveLast != null) {
        detail = detail!.copyWith(
          lastPrice: liveLast,
          // kalau kamu punya field changePoint/changePct di StockDetail, isi juga:
          // changePoint: liveChangePoint,
          // changePct: liveChangePct,
        );
      }

      notifyListeners();
    });
  }

  /// Tutup koneksi live. Kalau [symbol] diisi, hanya ditutup bila koneksi yang
  /// sedang jalan memang milik simbol itu: halaman detail lama bisa di-dispose
  /// setelah halaman detail baru sudah membuka koneksinya sendiri.
  void stopLive({String? symbol}) {
    if (symbol != null && !_sameTicker(symbol.trim(), _wsSymbol)) return;
    _wsSub?.cancel();
    _wsSub = null;
    _ws?.close();
    _ws = null;
    _wsSymbol = null;
  }

  @override
  void dispose() {
    stopLive();
    super.dispose();
  }
}
