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
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/utils/live_bar.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:flutter/material.dart';

class StockDetailProvider extends ChangeNotifier {
  final StocksService api;
  StockDetailProvider(this.api, {LiveSocketFactory? openSocket})
    : _openSocket = openSocket ?? ((Uri uri) => LiveSocket(uri));

  final LiveSocketFactory _openSocket;

  bool loading = false;
  String? error;

  StockDetail? detail;
  List<CandleItem> candles = const [];

  /// Jam data hari berjalan di [candles] diambil backend; null = tidak diketahui.
  DateTime? candlesAsOf;

  /// Interval [candles] (dari [loadAll]/[fetchCandles] terakhir yang berhasil). Selama timeframe
  /// baru dimuat, [candles] dan ini masih milik timeframe sebelumnya.
  String get candleInterval => _candleInterval;
  String _candleInterval = '1m';
  KeyStatsLatest? latest;
  List<DividendItem> dividends = const [];
  List<RatioItem> ratios = const [];

  List<dynamic> earningsMatrix = [];

  // State terpisah, JANGAN reuse `candles`/`candleInterval` yang dipakai chart inline
  ChartTimeframe tvTimeframe = ChartTimeframe.defaultTimeframe;
  ChartPayload? tvChartPayload;

  /// Timeframe [tvChartPayload]: tertinggal dari [tvTimeframe] selama timeframe baru dimuat.
  ChartTimeframe get tvPayloadTimeframe => _tvPayloadTimeframe ?? tvTimeframe;
  ChartTimeframe? _tvPayloadTimeframe;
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
    final candleSeq = _candleSeq;

    if (!_sameTicker(_ticker, ticker)) {
      // Ticker berganti: jangan biarkan nama, harga, chart ticker lama tampil
      // di bawah ticker baru selama loading (atau selamanya kalau gagal).
      detail = null;
      candles = const [];
      candlesAsOf = null;
      latest = null;
      dividends = const [];
      ratios = const [];
      earningsMatrix = [];
      _resetLive();
    }
    _ticker = ticker;

    loading = true;
    error = null;
    notifyListeners();

    try {
      final futures = await Future.wait([
        api.getDetail(ticker), // futures[0] (StockDetail)
        withCandles
            ? api.getCandlePayload(
                ticker,
                interval: candleInterval,
                limit: candleLimit,
              )
            : Future<CandlePayload?>.value(), // futures[1] (CandlePayload?)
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
      final CandlePayload? loaded = futures[1] as CandlePayload?;
      // Timeframe diganti selagi memuat: candle yang dipilih user yang dipakai.
      if (loaded != null && candleSeq == _candleSeq) {
        candles = loaded.candles;
        candlesAsOf = loaded.asOf;
        _candleInterval = candleInterval;
      }

      // Karena futures[2] bisa me-return null (jika API error 404),
      // kita cast ke nullable KeyStatsLatest?
      latest = futures[2] as KeyStatsLatest?;

      dividends = futures[3] as List<DividendItem>;
      ratios = futures[4] as List<RatioItem>;
      earningsMatrix = futures[5] as List<dynamic>;
    } catch (e) {
      if (seq != _loadSeq) return;
      error = friendlyError(e, fallback: 'Gagal memuat data saham.');
      if (withCandles && candleSeq == _candleSeq) _candlesFailed(candleInterval);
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
    error = null;
    notifyListeners();

    try {
      final result = await api.getCandlePayload(
        ticker,
        interval: interval,
        limit: limit,
      );
      if (seq != _candleSeq || !_sameTicker(ticker, _ticker)) return;
      candles = result.candles;
      candlesAsOf = result.asOf;
      _candleInterval = interval;
    } catch (e) {
      if (seq != _candleSeq) return;
      error = friendlyError(e, fallback: 'Gagal memuat data saham.');
      _candlesFailed(interval);
    } finally {
      if (seq == _candleSeq) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Candle [interval] gagal dimuat: candle timeframe lain jangan tampil di bawah pilihan itu.
  void _candlesFailed(String interval) {
    if (interval == _candleInterval) return;
    candles = const [];
    candlesAsOf = null;
  }

  Future<void> setTvTimeframe(String ticker, ChartTimeframe timeframe) async {
    if (tvTimeframe == timeframe && _tvTicker == ticker) return;
    tvTimeframe = timeframe;
    await fetchTvCandles(ticker);
  }

  /// Chart yang tampil di timeframe [tvTimeframe]; null = belum ada.
  void _setTvPayload(ChartPayload? payload) {
    tvChartPayload = payload;
    _tvPayloadTimeframe = payload == null ? null : tvTimeframe;
  }

  /// Payload dari [_tvCache] kalau masih segar; kalau tidak, ambil dari backend.
  Future<void> fetchTvCandles(String ticker) async {
    final ChartTimeframe timeframe = tvTimeframe;
    // Jangan tampilkan chart emiten sebelumnya selagi emiten baru dimuat.
    if (_tvTicker != ticker) _setTvPayload(null);
    _tvTicker = ticker;

    final ChartPayload? cached = _tvCache.get(ticker, timeframe);
    if (cached != null) {
      _setTvPayload(cached);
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
    // Gagal pindah timeframe: chart lama jangan tampil di bawah pilihan yang baru. Gagal memuat
    // ulang timeframe yang sama: chart lama tetap.
    if (payload != null || _tvPayloadTimeframe != timeframe) _setTvPayload(payload);
    errTv = error;
    loadingTv = false;
    notifyListeners();
  }

  // ===================== LIVE WS (1 ticker) =====================
  LiveSocket? _socket;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  String? _wsSymbol;

  /// Halaman yang terakhir memanggil [startLive]; hanya dia yang boleh menutup koneksinya.
  Object? _liveOwner;

  double? liveLast;
  double? liveChangePoint;
  double? liveChangePct;
  DateTime? liveTs;
  PriceStamp? _liveStamp;

  /// Tanggal dan jam harga live terakhir (untuk label kesegaran); null = belum ada tick.
  PriceStamp? get liveStamp => _liveStamp;

  LiveStatus get liveStatus => _socket?.status.value ?? LiveStatus.connecting;

  /// [candles] dengan candle terakhir mengikuti harga live, hanya bila harga itu memang milik
  /// bar terakhir (lihat [liveFitsLastBar]); selain itu [candles] apa adanya.
  List<CandleItem> get chartCandles {
    final double? last = liveLast;
    final PriceStamp? stamp = _liveStamp;
    if (last == null || stamp == null || candles.isEmpty) return candles;
    final CandleItem bar = candles.last;
    if (!liveFitsLastBar(
      barStart: bar.ts,
      interval: _candleInterval,
      stamp: stamp,
      candlesAsOf: candlesAsOf,
    )) {
      return candles;
    }
    final double high = bar.high ?? bar.close ?? last;
    final double low = bar.low ?? bar.close ?? last;
    return <CandleItem>[
      ...candles.take(candles.length - 1),
      CandleItem(
        ts: bar.ts,
        open: bar.open ?? last,
        high: high > last ? high : last,
        low: low < last ? low : last,
        close: last,
        volume: bar.volume,
      ),
    ];
  }

  void _resetLive() {
    liveLast = null;
    liveChangePoint = null;
    liveChangePct = null;
    liveTs = null;
    _liveStamp = null;
  }

  /// Halaman detail [ticker] mulai dibuka: buang harga dari kunjungan sebelumnya, yang jamnya sudah
  /// tidak diketahui. Halaman kedua untuk saham yang koneksinya masih terbuka tidak dikosongkan.
  ///
  /// Dipanggil dari `initState` (sebelum frame pertama), jadi tidak memberi tahu listener;
  /// [loadAll] menyusul sesudah frame itu.
  void beginVisit(String ticker) {
    if (_socket != null && _sameTicker(_wsSymbol, ticker)) return;
    _resetLive();
    detail = detail?.withoutLastPrice();
  }

  /// Buka harga live [symbol] untuk halaman [owner], yang sejak itu memegang koneksinya.
  void startLive({
    required String wsBaseUrl,
    required String symbol,
    required Object owner,
  }) {
    final sym = symbol.trim().toUpperCase();
    if (sym.isEmpty) return;
    _liveOwner = owner;

    // Jangan dobel koneksi kalau masih symbol yang sama
    if (_socket != null && _wsSymbol == sym) return;

    _closeLive(); // tutup koneksi lama bila ada
    _resetLive(); // harga dari koneksi lama sudah usang, juga untuk saham yang sama

    _wsSymbol = sym;
    final LiveSocket socket = _openSocket(
      Uri.parse('$wsBaseUrl/ws/prices?symbols=$sym'),
    );
    _socket = socket;
    socket.status.addListener(notifyListeners);
    _wsSub = socket.messages.listen((Map<String, dynamic> msg) {
      // Pesan dari koneksi ticker sebelumnya yang belum sempat berhenti: abaikan.
      if (!identical(_socket, socket)) return;
      _onTick(sym, msg);
    });
  }

  void _onTick(String sym, Map<String, dynamic> msg) {
    if (msg['type'] != 'tick') return;
    final data = msg['data'];
    if (data is! Map) return;
    final rowAny = data[sym];
    if (rowAny is! Map) return;
    final row = Map<String, dynamic>.from(rowAny);

    liveLast = (row['last'] as num?)?.toDouble();
    liveChangePoint = (row['change_point'] as num?)?.toDouble();
    liveChangePct = (row['change_pct'] as num?)?.toDouble();
    final d = row['date']?.toString();
    if (d != null) liveTs = DateTime.tryParse(d);
    _liveStamp = PriceStamp.fromJson(row) ?? _liveStamp;

    // Patch ke model detail biar UI yang pakai detail juga ikut hidup
    if (detail != null && liveLast != null && _sameTicker(detail!.ticker, sym)) {
      detail = detail!.copyWith(lastPrice: liveLast);
    }
    notifyListeners();
  }

  /// Halaman [owner] ditutup: koneksinya ikut ditutup, kecuali sudah dipegang halaman lain. Halaman
  /// detail lama baru dibuang sesudah halaman detail baru (bisa saham yang sama) memanggil [startLive].
  void stopLive({required Object owner}) {
    if (!identical(owner, _liveOwner)) return;
    _liveOwner = null;
    _closeLive();
  }

  void _closeLive() {
    final LiveSocket? socket = _socket;
    _socket = null;
    _wsSymbol = null;
    _wsSub?.cancel();
    _wsSub = null;
    if (socket != null) {
      socket.status.removeListener(notifyListeners);
      socket.close();
    }
  }

  @override
  void dispose() {
    _closeLive();
    super.dispose();
  }
}
