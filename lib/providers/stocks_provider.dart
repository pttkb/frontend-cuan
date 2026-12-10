import 'package:cuan_app/config/app_config.dart';
import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/controllers/chart_payload_cache.dart';
import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/data/model/chart_timeframe.dart';
import 'package:cuan_app/pages/screen/home_page.dart' show Ohlc;
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';

class StocksProvider extends ChangeNotifier {
  final StocksService _svc;
  final AuthService _auth;
  StocksProvider(this._svc, this._auth, {LiveSocketFactory? openSocket})
    : _openSocket = openSocket ?? ((Uri uri) => LiveSocket(uri));

  final LiveSocketFactory _openSocket;
  // List<StockListItem> _items = [];
  // bool _loading = false;
  // String? _error;

  // List<StockListItem> get items => _items;
  // bool get loading => _loading;
  // String? get error => _error;

  // Future<void> fetch({String? filter, int limit = 10}) async {
  //   _loading = true; _error = null; notifyListeners();
  //   try {
  //     _items = await _svc.listStocks(filter: filter, limit: limit);
  //   } catch (e) {
  //     _error = e.toString();
  //   } finally {
  //     _loading = false; notifyListeners();
  //   }
  // }
  // state tiap tab
  bool loadingWatch = false,
      loadingGainers = false,
      loadingLosers = false,
      loadingVolume = false,
      loadingForeignBuy = false,
      loadingForeignSell = false;
  String? errWatch,
      errGainers,
      errLosers,
      errVolume,
      errForeignBuy,
      errForeignSell;

  List<StockListItem>? watchlist;
  List<StockListItem>? topGainers;
  List<StockListItem>? topLosers;
  List<StockListItem>? topVolume;
  List<StockListItem>? topForeignBuy;
  List<StockListItem>? topForeignSell;

  /// Tanggal bursa data Top Gainers/Losers/Volume (data penutupan, bukan harga live).
  DateTime? topAsOf;

  /// Contoh: "Data penutupan 27 Okt 2026". Null kalau tanggalnya belum diketahui.
  String? get topAsOfLabel {
    final d = topAsOf;
    if (d == null) return null;
    const bulan = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return 'Data penutupan ${d.day} ${bulan[d.month - 1]} ${d.year}';
  }

  // ====== IHSG / INDEX CANDLES UNTUK HOME_PAGE ======
  bool loadingIndex = false;
  String? errIndex;
  List<CandleItem> ihsgCandles = [];
  ChartPayload? ihsgChartPayload;

  // ====== IHSG UNTUK HALAMAN TRADING VIEW (terpisah dari home_page) ======
  bool loadingTv = false;
  String? errTv;
  ChartPayload? tvChartPayload;

  /// Resolusi candle di halaman chart TradingView, BUKAN window waktu.
  ChartTimeframe tvTimeframe = ChartTimeframe.defaultTimeframe;

  /// Timeframe [tvChartPayload]: tertinggal dari [tvTimeframe] selama timeframe baru dimuat.
  ChartTimeframe get tvPayloadTimeframe => _tvPayloadTimeframe ?? tvTimeframe;
  ChartTimeframe? _tvPayloadTimeframe;
  static const String _ihsgSymbol = 'IHSG';
  final ChartPayloadCache _tvCache = ChartPayloadCache();

  // ========== HELPER: overlay harga live dari GOAPI ==========
  // Future<List<StockListItem>> _applyLivePrices(List<StockListItem> list) async {
  //   if (list.isEmpty) return list;

  //   final tickers = list.map((e) => e.ticker).toList();
  //   try {
  //     final liveMap = await _svc.fetchLivePrices(tickers);

  //     return list.map((s) {
  //       final lp = liveMap[s.ticker.toUpperCase()];
  //       if (lp == null)
  //         return s; // kalau harga live nggak ada, pakai versi lama

  //       return s.copyWith(
  //         lastPrice: lp.last,
  //         changePoint: lp.changePoint,
  //         changePct: lp.changePct,
  //       );
  //     }).toList();
  //   } catch (e) {
  //     // kalau GOAPI error, balikin list apa adanya
  //     return list;
  //   }
  // }

  // ==================== TABS LIST ====================
  // Future<void> fetchWatchlist({bool force = false}) async {
  //   if (watchlist != null && !force) return;
  //   loadingWatch = true;
  //   errWatch = null;
  //   notifyListeners();
  //   try {
  //     // list dari DB (filter=watchlist), bukan dari GOAPI
  //     watchlist = await _svc.list(
  //       filter: 'watchlist',
  //       limit: 50,
  //       useLiveSource: false,
  //     );
  //     // overlay harga live dari GOAPI
  //     watchlist = await _applyLivePrices(watchlist!);
  //   } catch (e) {
  //     errWatch = 'Gagal memuat watchlist';
  //   } finally {
  //     loadingWatch = false;
  //     notifyListeners();
  //   }
  // }

  // Future<void> fetchGainers({bool force = false}) async {
  //   if (topGainers != null && !force) return;
  //   loadingGainers = true;
  //   errGainers = null;
  //   notifyListeners();
  //   try {
  //     topGainers = await _svc.list(
  //       filter: 'top_gainers',
  //       limit: 50,
  //       useLiveSource: false,
  //     );
  //     topGainers = await _applyLivePrices(topGainers!);
  //   } catch (e) {
  //     errGainers = 'Gagal memuat top gainers';
  //   } finally {
  //     loadingGainers = false;
  //     notifyListeners();
  //   }
  // }

  // Future<void> fetchLosers({bool force = false}) async {
  //   if (topLosers != null && !force) return;
  //   loadingLosers = true;
  //   errLosers = null;
  //   notifyListeners();
  //   try {
  //     topLosers = await _svc.list(
  //       filter: 'top_losers',
  //       limit: 50,
  //       useLiveSource: false,
  //     );
  //     topLosers = await _applyLivePrices(topLosers!);
  //   } catch (e) {
  //     errLosers = 'Gagal memuat top losers';
  //   } finally {
  //     loadingLosers = false;
  //     notifyListeners();
  //   }
  // }

  // Future<void> fetchVolume({bool force = false}) async {
  //   if (topVolume != null && !force) return;
  //   loadingVolume = true;
  //   errVolume = null;
  //   notifyListeners();
  //   try {
  //     topVolume = await _svc.list(
  //       filter: 'top_volume',
  //       limit: 50,
  //       useLiveSource: false,
  //     );
  //     topVolume = await _applyLivePrices(topVolume!);
  //   } catch (e) {
  //     errVolume = 'Gagal memuat top volume';
  //   } finally {
  //     loadingVolume = false;
  //     notifyListeners();
  //   }
  // }

  // ========== HELPER: overlay harga live dari API Detail ==========
  Future<List<StockListItem>> _applyLivePrices(List<StockListItem> list) async {
    if (list.isEmpty) return list;

    // Bikin copy list agar urutannya tidak berantakan
    final newList = List<StockListItem>.from(list);

    // Gunakan Future.wait agar request API berjalan PARALEL (bersamaan).
    await Future.wait(
      newList.asMap().entries.map((entry) async {
        final index = entry.key;
        final item = entry.value;

        try {
          // Panggil endpoint /stocks/BBCA yang ngasih harga update via detailRaw
          final detail = await _svc.detailRaw(item.ticker);

          final lastPrice =
              (detail['last_price'] as num?)?.toDouble() ?? item.lastPrice;
          final prevClose =
              (detail['prev_close'] as num?)?.toDouble() ?? item.prevClose;

          double chg = 0.0;
          double pct = 0.0;

          // Hitung change & percentage secara manual
          if (lastPrice != null && prevClose != null && prevClose > 0) {
            chg = lastPrice - prevClose;
            pct = (chg / prevClose) * 100.0;
          }

          // Timpa data lama dengan data baru yang fresh!
          newList[index] = item.copyWith(
            lastPrice: lastPrice,
            prevClose: prevClose,
            changePoint: chg,
            changePct: pct,
          );
        } catch (e) {
          // Kalau API error/timeout, abaikan dan biarkan pakai harga lama dari DB
          debugPrint('Gagal overlay harga untuk ${item.ticker}');
        }
      }),
    );

    return newList;
  }

  //LAMA
  // Future<void> fetchWatchlist({bool force = false}) async {
  //   if (watchlist != null && !force) return;
  //   loadingWatch = true; errWatch = null; notifyListeners();
  //   try {
  //     // Backend sekarang langsung balikin list yang sudah ada harganya!
  //     watchlist = await _svc.list(filter: 'watchlist', limit: 50);
  //   } catch (e) {
  //     errWatch = 'Gagal memuat watchlist';
  //   } finally {
  //     loadingWatch = false; notifyListeners();
  //   }
  // }
  //BARU
  Future<void> fetchWatchlist({bool force = false}) async {
    if (watchlist != null && !force) return;
    loadingWatch = true;
    errWatch = null;
    notifyListeners();
    try {
      // // 1. Ambil list dari database lokal dulu (harganya mungkin telat)
      // var dataDB = await _svc.list(filter: 'watchlist', limit: 50);

      // // 2. TIMPA harganya dengan data paling update dari endpoint /stocks/{ticker}
      // watchlist = await _applyLivePrices(dataDB);
      // Cukup ambil dari DB lokal — harga live biar WS yang isi
      watchlist = await _svc.list(filter: 'watchlist', limit: 50);
    } catch (e) {
      errWatch = 'Gagal memuat watchlist';
    } finally {
      loadingWatch = false;
      notifyListeners();
    }
    _syncWatchSocket();
  }

  Future<void> fetchGainers({bool force = false}) async {
    if (topGainers != null && !force) return;
    loadingGainers = true;
    errGainers = null;
    notifyListeners();
    try {
      final r = await _svc.listTop(filter: 'top_gainers', limit: 50);
      topGainers = r.items;
      topAsOf = r.asOf ?? topAsOf;
    } catch (e) {
      errGainers = 'Gagal memuat top gainers';
    } finally {
      loadingGainers = false;
      notifyListeners();
    }
  }

  Future<void> fetchLosers({bool force = false}) async {
    if (topLosers != null && !force) return;
    loadingLosers = true;
    errLosers = null;
    notifyListeners();
    try {
      final r = await _svc.listTop(filter: 'top_losers', limit: 50);
      topLosers = r.items;
      topAsOf = r.asOf ?? topAsOf;
    } catch (e) {
      errLosers = 'Gagal memuat top losers';
    } finally {
      loadingLosers = false;
      notifyListeners();
    }
  }

  Future<void> fetchVolume({bool force = false}) async {
    if (topVolume != null && !force) return;
    loadingVolume = true;
    errVolume = null;
    notifyListeners();
    try {
      final r = await _svc.listTop(filter: 'top_volume', limit: 50);
      topVolume = r.items;
      topAsOf = r.asOf ?? topAsOf;
    } catch (e) {
      errVolume = 'Gagal memuat top volume';
    } finally {
      loadingVolume = false;
      notifyListeners();
    }
  }

  Future<void> fetchForeignBuy({bool force = false}) async {
    if (topForeignBuy != null && !force) return;
    loadingForeignBuy = true;
    errForeignBuy = null;
    notifyListeners();
    try {
      final r = await _svc.listTop(filter: 'top_foreign_buy', limit: 50);
      topForeignBuy = r.items;
      topAsOf = r.asOf ?? topAsOf;
    } catch (e) {
      errForeignBuy = 'Gagal memuat net foreign buy';
    } finally {
      loadingForeignBuy = false;
      notifyListeners();
    }
  }

  Future<void> fetchForeignSell({bool force = false}) async {
    if (topForeignSell != null && !force) return;
    loadingForeignSell = true;
    errForeignSell = null;
    notifyListeners();
    try {
      final r = await _svc.listTop(filter: 'top_foreign_sell', limit: 50);
      topForeignSell = r.items;
      topAsOf = r.asOf ?? topAsOf;
    } catch (e) {
      errForeignSell = 'Gagal memuat net foreign sell';
    } finally {
      loadingForeignSell = false;
      notifyListeners();
    }
  }

  String indexInterval =
      '1D'; // rentang chip: '1D' | '1W' | '1M' | '3M' | 'YTD' | '1Y'

  Future<void> setIndexInterval(String v) async {
    if (indexInterval == v) return;
    indexInterval = v;
    await fetchIndexCandles(force: true);
    notifyListeners();
  }

  /// Candles IHSG untuk chart di HomePage.
  /// Ganti 'IHSG' kalau ticker index di backend kamu beda (mis: '^JKSE').
  // Future<void> fetchIndexCandles({bool force = false}) async {
  //   if (ihsgCandles.isNotEmpty && !force) return;

  //   loadingIndex = true;
  //   errIndex = null;
  //   notifyListeners();

  //   try {
  //     ihsgCandles = await _svc.getIndexCandles(
  //       symbol: 'COMPOSITE', // IHSG
  //       interval: indexInterval,
  //       // limit: indexInterval == '1d' ? 60 : 120,
  //       limit: indexInterval == '1m' ? 390 : (indexInterval == '1d' ? 60 : 120),
  //     );
  //   } catch (e) {
  //     errIndex = 'Gagal memuat chart IHSG';
  //   } finally {
  //     loadingIndex = false;
  //     notifyListeners();
  //   }
  // }
  /// Ukuran candle & jumlah bar per chip rentang chart IHSG di Home (permintaan tim):
  /// 1D @menit, 1W & 1M @hari, 3M @minggu, YTD & 1Y @bulan.
  static ({String interval, int limit}) _indexCandleSpec(String range) =>
      switch (range) {
        '1D' => (interval: '1m', limit: 390), // ~09:00-16:00
        '1W' => (interval: '1d', limit: 5), // 5 hari bursa
        '1M' => (interval: '1d', limit: 22), // ~22 hari bursa
        '3M' => (interval: '1w', limit: 13), // ~13 minggu
        'YTD' => (
          interval: '1M',
          limit: DateTime.now().month,
        ), // Januari s.d. bulan ini
        '1Y' => (interval: '1M', limit: 12),
        _ => (interval: '1d', limit: 60),
      };

  static const Duration _wibOffset = Duration(hours: 7);

  /// Candle intraday di hari bursa terakhir saja (tanggal WIB candle terakhir), untuk chip 1D.
  /// Di akhir pekan / sebelum bursa buka hasilnya sesi terakhir, bukan grafik kosong.
  static List<Ohlc> _lastSessionBars(List<Ohlc> bars) {
    if (bars.isEmpty) return bars;
    DateTime wibDate(DateTime time) {
      final DateTime wib = time.toUtc().add(_wibOffset);
      return DateTime.utc(wib.year, wib.month, wib.day);
    }

    final DateTime lastSession = wibDate(bars.last.time);
    return bars.sublist(
      bars.indexWhere((Ohlc bar) => wibDate(bar.time) == lastSession),
    );
  }

  /// Naik setiap permintaan chart IHSG; jawaban dengan nomor lama dibuang supaya chip yang
  /// diganti cepat (1D -> 1W -> 1M) tidak berakhir menampilkan rentang yang salah.
  int _indexSeq = 0;

  /// Rentang (chip) milik [ihsgCandles] yang sedang tampil: tertinggal dari [indexInterval] selama
  /// rentang baru dimuat.
  String get ihsgCandlesRange => _ihsgCandlesRange ?? indexInterval;
  String? _ihsgCandlesRange;

  /// Candles IHSG untuk chart di HomePage.
  Future<void> fetchIndexCandles({bool force = false}) async {
    if (ihsgCandles.isNotEmpty && !force) return;
    final int seq = ++_indexSeq;

    loadingIndex = true;
    errIndex = null;
    notifyListeners();

    try {
      await _loadIndexBars(seq);
    } catch (e) {
      if (seq != _indexSeq) return;
      errIndex = friendlyError(e, fallback: 'Gagal memuat chart IHSG.');
      // Gagal pindah rentang: jangan biarkan bar rentang lama tampil di bawah chip baru.
      if (_ihsgCandlesRange != indexInterval) {
        ihsgCandles = [];
        ihsgChartPayload = null;
        _ihsgCandlesRange = null;
      }
    } finally {
      if (seq == _indexSeq) {
        loadingIndex = false;
        notifyListeners();
      }
    }
  }

  /// Kapan grafik IHSG terakhir berhasil dimuat (null = belum pernah).
  DateTime? ihsgFetchedAt;

  /// True kalau grafik IHSG belum pernah dimuat atau sudah lebih tua dari [maxAge].
  bool isIndexStale(Duration maxAge) =>
      ihsgFetchedAt == null ||
      DateTime.now().difference(ihsgFetchedAt!) > maxAge;

  /// Muat ulang grafik IHSG intraday (chip 1D) TANPA spinner dan tanpa menghapus grafik yang
  /// sedang tampil: dipanggil berkala selama bursa buka supaya candle menit baru muncul sendiri.
  /// Gagal -> grafik lama tetap tampil (jaringan sesaat bukan alasan menampilkan error).
  Future<void> refreshIndexQuietly() async {
    if (loadingIndex || indexInterval != '1D') return;
    try {
      if (await _loadIndexBars(++_indexSeq)) notifyListeners();
    } catch (_) {
      // abaikan; coba lagi di putaran berikutnya
    }
  }

  /// Ambil bar rentang yang aktif saat dipanggil. Jawaban yang datang setelah permintaan lain
  /// dimulai ([seq] bukan yang terbaru) dibuang -> false.
  Future<bool> _loadIndexBars(int seq) async {
    final String range = indexInterval;
    final ({String interval, int limit}) candles = _indexCandleSpec(range);

    // Panggil endpoint baru yang sudah punya indikator
    final ChartPayload payload = await _svc.getIhsgChartWithIndicators(
      interval: candles.interval,
      limit: candles.limit,
    );
    if (seq != _indexSeq) return false;
    final List<Ohlc> bars = range == '1D'
        ? _lastSessionBars(payload.candles)
        : payload.candles;
    ihsgChartPayload = ChartPayload(candles: bars);

    // Tetap isi ihsgCandles agar widget lama tidak rusak
    ihsgCandles = bars
        .map(
          (Ohlc e) => CandleItem(
            ts: e.time,
            open: e.open,
            high: e.high,
            low: e.low,
            close: e.close,
            volume: e.volume.toInt(),
          ),
        )
        .toList();
    _ihsgCandlesRange = range;
    ihsgFetchedAt = DateTime.now();
    return true;
  }

  /// Ganti resolusi candle di halaman TradingView (Model B: resolusi, bukan window).
  /// TERPISAH dari setIndexInterval() yang dipakai home_page, biar ga saling ganggu.
  Future<void> setTvTimeframe(ChartTimeframe timeframe) async {
    if (tvTimeframe == timeframe) return;
    tvTimeframe = timeframe;
    await fetchTvCandles();
  }

  /// Chart yang tampil di timeframe [tvTimeframe]; null = belum ada.
  void _setTvPayload(ChartPayload? payload) {
    tvChartPayload = payload;
    _tvPayloadTimeframe = payload == null ? null : tvTimeframe;
  }

  /// Candles IHSG untuk halaman TradingViewChartPage (IHSG).
  /// interval yang dikirim ke backend = resolusi asli ([ChartTimeframe.apiInterval]),
  /// BUKAN mapping window kayak di fetchIndexCandles(): tiap candle = 1 resolusi.
  /// Payload dari [_tvCache] kalau masih segar; kalau tidak, ambil dari backend.
  Future<void> fetchTvCandles() async {
    final ChartTimeframe timeframe = tvTimeframe;
    final ChartPayload? cached = _tvCache.get(_ihsgSymbol, timeframe);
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
      payload = await _svc.getIhsgChartWithIndicators(
        interval: timeframe.apiInterval,
        limit: timeframe.limit,
      );
      _tvCache.put(_ihsgSymbol, timeframe, payload);
    } catch (e) {
      error = friendlyError(e, fallback: 'Gagal memuat chart.');
    }
    // User sudah pindah timeframe: hasil ini cukup masuk cache.
    if (timeframe != tvTimeframe) return;
    // Gagal pindah timeframe: chart lama jangan tampil di bawah pilihan yang baru. Gagal memuat
    // ulang timeframe yang sama: chart lama tetap.
    if (payload != null || _tvPayloadTimeframe != timeframe) _setTvPayload(payload);
    errTv = error;
    loadingTv = false;
    notifyListeners();
  }

  // ==================== WATCHLIST OPERATIONS ====================
  Future<void> addToWatchlist(String ticker) async {
    await _auth.addWatchlist(ticker);
    await fetchWatchlist(force: true);
  }

  Future<void> removeFromWatchlist(String ticker) async {
    await _auth.deleteWatchlist(ticker);
    // optimistik: hapus lokal jika ada
    watchlist = (watchlist ?? [])..removeWhere((e) => e.ticker == ticker);
    notifyListeners();
    _syncWatchSocket();
  }

  Future<void> toggleWatchlist(
    String ticker, {
    required bool nowInWatchlist,
  }) async {
    try {
      if (nowInWatchlist) {
        await removeFromWatchlist(ticker);
      } else {
        await addToWatchlist(ticker);
      }
    } catch (e) {
      // tampilkan snackbar/toast dari UI kalau perlu
      rethrow;
    }
  }

  bool _patchListBySymbol(List<StockListItem>? list, Map<String, dynamic> row) {
    if (list == null || list.isEmpty) return false;

    final sym = (row['symbol'] ?? '').toString().toUpperCase();
    if (sym.isEmpty) return false;

    final i = list.indexWhere((x) => x.ticker.toUpperCase() == sym);
    if (i < 0) return false;

    final last = (row['last'] as num?)?.toDouble();
    final chg = (row['change_point'] as num?)?.toDouble();
    final pct = (row['change_pct'] as num?)?.toDouble();
    final logo = row['logo_url']?.toString();

    final old = list[i];
    final logoChanged = logo != null && logo.isNotEmpty && logo != old.logoUrl;
    // Harga sama (mis. pesan pertama setelah menyambung ulang): jangan ganti objeknya, supaya
    // tidak ada rebuild/kedip palsu.
    if ((last == null || last == old.lastPrice) &&
        (chg == null || chg == old.changePoint) &&
        (pct == null || pct == old.changePct) &&
        !logoChanged) {
      return false;
    }
    list[i] = old.copyWith(
      lastPrice: last,
      changePoint: chg,
      changePct: pct,
      logoUrl: (logo != null && logo.isNotEmpty) ? logo : null,
    );

    return true;
  }

  // ==================== HARGA LIVE (WebSocket) ====================
  // Provider memegang sendiri langganannya: Home hanya menyatakan live diinginkan atau tidak.
  // Kumpulan ticker Watchlist berubah (tambah/hapus/muat ulang) -> langganan ikut diperbarui.

  bool _watchLiveWanted = false;
  LiveSocket? _watchSocket;
  StreamSubscription<Map<String, dynamic>>? _watchSub;
  Set<String> _watchSymbols = const <String>{};
  final Map<String, PriceStamp> _watchStamps = <String, PriceStamp>{};

  LiveStatus get watchStatus =>
      _watchSocket?.status.value ?? LiveStatus.connecting;

  /// Cap kesegaran untuk seluruh Watchlist (lihat [watchlistStamp]); null = belum ada data.
  PriceStamp? watchlistStampNow(DateTime nowUtc) => watchlistStamp(<PriceStamp>[
    for (final StockListItem s in watchlist ?? const <StockListItem>[])
      if (_watchStamps[s.ticker.toUpperCase()] case final PriceStamp stamp) stamp,
  ], nowUtc);

  void setWatchlistLive(bool wanted) {
    _watchLiveWanted = wanted;
    _syncWatchSocket();
  }

  void _syncWatchSocket() {
    final Set<String> desired = _watchLiveWanted
        ? <String>{
            for (final StockListItem s in watchlist ?? const <StockListItem>[])
              if (s.ticker.trim().isNotEmpty) s.ticker.trim().toUpperCase(),
          }
        : const <String>{};
    if (desired.isEmpty) {
      // Tidak pernah membuka /ws/prices tanpa simbol (server menutup 1008 -> menyambung terus)
      _closeWatchSocket();
      return;
    }
    if (_watchSocket != null && setEquals(desired, _watchSymbols)) return;
    _closeWatchSocket();
    _watchSymbols = desired;
    final List<String> sorted = desired.toList()..sort();
    final LiveSocket socket = _openSocket(
      Uri.parse('${AppConfig.wsBaseUrl}/ws/prices?symbols=${sorted.join(',')}'),
    );
    _watchSocket = socket;
    socket.status.addListener(notifyListeners);
    _watchSub = socket.messages.listen(_onWatchMessage);
  }

  void _closeWatchSocket() {
    final LiveSocket? socket = _watchSocket;
    if (socket == null) return;
    _watchSocket = null;
    _watchSymbols = const <String>{};
    socket.status.removeListener(notifyListeners);
    _watchSub?.cancel();
    _watchSub = null;
    socket.close();
  }

  void _onWatchMessage(Map<String, dynamic> msg) {
    if (msg['type'] != 'tick') return;
    final data = msg['data'];
    if (data is! Map) return;
    bool changed = false;
    for (final entry in data.entries) {
      final v = entry.value;
      if (v is! Map) continue;
      final row = Map<String, dynamic>.from(v);
      final String sym = entry.key.toString().toUpperCase();
      row['symbol'] = sym;
      // Hanya Watchlist yang di-live. Top Gainers/Losers/Volume adalah data penutupan hari
      // bursa terakhir (Invezgo, End of Day): menimpanya dengan harga live membuat saham yang
      // kemarin naik tampil turun di Top Gainers (dan sebaliknya).
      changed = _patchListBySymbol(watchlist, row) || changed;
      final PriceStamp? stamp = PriceStamp.fromJson(row);
      if (stamp != null && stamp != _watchStamps[sym]) {
        _watchStamps[sym] = stamp;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  @override
  void dispose() {
    _closeWatchSocket();
    _closeIhsgSocket();
    super.dispose();
  }

  double? ihsgLast;
  double? ihsgChangePoint;
  double? ihsgChangePct;
  DateTime? ihsgTs;

  /// Tanggal dan jam data IHSG terakhir (`data_date`/`as_of` dari /ws/ihsg).
  PriceStamp? ihsgStamp;

  LiveSocket? _ihsgSocket;
  StreamSubscription<Map<String, dynamic>>? _ihsgSub;

  LiveStatus get ihsgStatus =>
      _ihsgSocket?.status.value ?? LiveStatus.connecting;

  void setIhsgLive(bool wanted) {
    if (!wanted) {
      _closeIhsgSocket();
      return;
    }
    if (_ihsgSocket != null) return;
    final LiveSocket socket = _openSocket(Uri.parse('${AppConfig.wsBaseUrl}/ws/ihsg'));
    _ihsgSocket = socket;
    socket.status.addListener(notifyListeners);
    _ihsgSub = socket.messages.listen(_onIhsgMessage);
  }

  void _closeIhsgSocket() {
    final LiveSocket? socket = _ihsgSocket;
    if (socket == null) return;
    _ihsgSocket = null;
    socket.status.removeListener(notifyListeners);
    _ihsgSub?.cancel();
    _ihsgSub = null;
    socket.close();
  }

  void _onIhsgMessage(Map<String, dynamic> msg) {
    if (msg['type'] != 'ihsg_tick') return;
    final data = msg['data'];
    if (data is! Map) return;
    final row = Map<String, dynamic>.from(data);

    ihsgLast = (row['last'] as num?)?.toDouble();
    ihsgChangePoint = (row['change_point'] as num?)?.toDouble();
    ihsgChangePct = (row['change_pct'] as num?)?.toDouble();
    final d = row['date']?.toString();
    if (d != null) ihsgTs = DateTime.tryParse(d);
    ihsgStamp = PriceStamp.fromJson(row, dateKey: 'data_date') ?? ihsgStamp;
    notifyListeners();
  }
}
