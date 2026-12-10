import 'package:cuan_app/components/freshness_label.dart';
import 'package:cuan_app/components/price_change.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:cuan_app/config/app_config.dart';
import 'package:cuan_app/utils/price_scale.dart';
import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/controllers/chart_data_source.dart';
import 'package:cuan_app/pages/screen/market_search_page.dart';
import 'package:cuan_app/pages/screen/tradingview_chart_page.dart';
import 'package:cuan_app/providers/stock_detail_provider.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/chart_status_view.dart';
import 'package:cuan_app/components/retry_on_reconnect.dart';
import 'package:cuan_app/components/chip_segment_row.dart';
import 'package:cuan_app/components/watch_star.dart';
import 'package:cuan_app/components/expand_header_on_tab_change.dart';
import 'package:cuan_app/utils/number_format.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/broker_summary_row.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/components/keep_alive_tab.dart';
import 'package:cuan_app/components/tab_list_view.dart';
import 'package:cuan_app/components/live_price.dart';
import 'package:cuan_app/components/loading_fade.dart';
import 'package:cuan_app/pages/screen/key_statistics_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

class StockDetailPage extends StatefulWidget {
  final String ticker;
  final String company;
  final int price;
  final int change;
  final double changePct;
  final String? logoUrl;

  const StockDetailPage({
    super.key,
    required this.ticker,
    required this.company,
    required this.price,
    required this.change,
    required this.changePct,
    this.logoUrl,
  });

  @override
  State<StockDetailPage> createState() => _StockDetailPageState();
}

class _StockDetailPageState extends State<StockDetailPage> {
  // final _ranges = const ['1M', '3M', '6M', '1Y', '10M', '30M', '1H', '1D'];
  final _ranges = const ['1m', '5m', '15m', '30m', '1H', '1D', '1W', '1M'];
  int _rangeIndex = 5;

  /// Timeframe candle yang sedang tampil di chart. Tertinggal dari
  /// [_rangeIndex] selama candle timeframe baru dimuat, supaya chart lama
  /// (yang meredup) tetap dibingkai sesuai datanya sendiri.
  String _chartRange(StockDetailProvider p) => _ranges.firstWhere(
    (String range) => _intervalForLabel(range) == p.candleInterval,
  );

  /// Muatan pertama belum selesai: kerangka halaman tampil. Muat ulang sesudah itu hanya mengganti
  /// bagian chart, jadi harga di header tetap terlihat.
  bool _firstLoad = true;

  bool _isCandle = true;
  // final Set<String> _overlaySet = {'MA', 'EMA', 'BOLL'};
  // final Set<String> _subSet = {'VOL', 'RSI', 'MACD'};
  String? _overlay = 'MA'; // default seperti prototype
  String? _sub = 'VOL';

  late StockDetailProvider _detailProvider;

  @override
  void initState() {
    super.initState();
    // trigger load SEKALI setelah widget mounted
    _detailProvider = context.read<StockDetailProvider>();
    _detailProvider.beginVisit(widget.ticker);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _load();

      final wsBaseUrl = AppConfig.wsBaseUrl;
      context.read<StockDetailProvider>().startLive(
        wsBaseUrl: wsBaseUrl,
        symbol: widget.ticker,
        owner: this,
      );
      context.read<StocksProvider>().fetchWatchlist();
    });
  }

  /// Muat semua data saham ini, candle-nya sesuai timeframe yang sedang dipilih.
  Future<void> _load() async {
    final String range = _ranges[_rangeIndex];
    await _detailProvider.loadAll(
      widget.ticker,
      candleInterval: _intervalForLabel(range),
      candleLimit: _limitForLabel(range),
    );
    if (mounted && _firstLoad) setState(() => _firstLoad = false);
  }

  /// Scroll luar NestedScrollView (header harga + chart).
  final ScrollController _outer = ScrollController();

  @override
  void dispose() {
    // Hanya tutup koneksi yang masih dipegang halaman ini (lihat StockDetailProvider.stopLive).
    _detailProvider.stopLive(owner: this);
    _outer.dispose();
    super.dispose();
  }

  String _intervalForLabel(String label) {
    switch (label) {
      case '1m':
        return '1m';
      case '5m':
        return '5m';
      case '15m':
        return '15m';
      case '30m':
        return '30m';
      case '1H':
        return '1h';
      case '1D':
        return '1d';
      case '1W':
        return '1w'; // FIX: candle per JAM, bukan per minggu
      case '1M':
        return '1M'; // FIX: candle per HARI, bukan per bulan
      default:
        return '1d';
    }
  }

  /// Candle ekstra untuk intraday: chart menampilkan candle hari ini saja, candle sebelumnya
  /// jadi warm-up indikator (MACD 12/26/9 butuh ~35 candle sebelum nilai pertamanya).
  static const int _indicatorWarmupBars = 60;

  int _limitForLabel(String label) {
    switch (label) {
      case '1m':
        // sliding window, sama pola kayak IHSG 1D
        return 195 + _indicatorWarmupBars;
      case '5m':
        return 100 + _indicatorWarmupBars;
      case '15m':
        return 60 + _indicatorWarmupBars;
      case '30m':
        return 48 + _indicatorWarmupBars;
      case '1H':
        return 48 + _indicatorWarmupBars;
      case '1D':
        return 500; // intraday hari ini
      case '1W':
        return 102; // ~40 jam bursa = 1 minggu terakhir
      // case '1W':
      //   return 52; // ~40 jam bursa = 1 minggu terakhir
      case '1M':
        return 24; // ~22 hari kerja bursa = 1 bulan terakhir
      default:
        return 200;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return DefaultTabController(
      length: 3,
      child: ExpandHeaderOnTabChange(
        outer: _outer,
        child: Consumer<StockDetailProvider>(
          builder: (_, p, __) {
            final bool mine =
                p.currentTicker?.toUpperCase() == widget.ticker.toUpperCase();
            // Abaikan data milik ticker lain (provider dipakai bersama).
            final d =
                p.detail?.ticker.toUpperCase() == widget.ticker.toUpperCase()
                ? p.detail
                : null;

            // status naik/turun berdasarkan last vs prevClose (fallback ke prop yang dibawa)
            final last = p.liveLast ?? d?.lastPrice;
            final prev = d?.prevClose; // prevClose dari REST saja, stabil
            // Belum ada harga untuk dihitung: perubahan ikut daftar, sama seperti harganya.
            final chg =
                p.liveChangePoint ??
                (last != null && prev != null
                    ? last - prev
                    : widget.change.toDouble());
            final pct =
                p.liveChangePct ??
                _safeChangePct(last, prev) ??
                widget.changePct;

            final isUp = chg >= 0;
            // final isUp = (last != null && prev != null)
            //     ? (last - prev) >= 0
            //     : widget.change >= 0;
            final open = d?.openPrice;
            final high = d?.highPrice;
            final low = d?.lowPrice;
            final Widget page = Scaffold(
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                toolbarHeight: 64,
                leading: IconButton(
                  icon: Icon(Icons.arrow_back, color: cs.onSurface),
                  onPressed: () => Navigator.pop(context),
                ),
                actions: [
                  IconButton(
                    icon: Icon(Icons.search, color: cs.onSurface),
                    // Sama dengan search di Home; saham yang dipilih menggantikan halaman ini
                    // dan back dari sana langsung ke Home.
                    onPressed: () =>
                        Navigator.push(context, searchRoute(backToHome: true)),
                  ),
                  Consumer<StocksProvider>(
                    builder: (_, sp, __) {
                      final inWatch = (sp.watchlist ?? const []).any(
                        (it) =>
                            it.ticker.toUpperCase() ==
                            widget.ticker.toUpperCase(),
                      );
                      return IconButton(
                        tooltip: inWatch
                            ? 'Hapus dari Watchlist'
                            : 'Tambah ke Watchlist',
                        // Ditambahkan: bintang "pop" + cincin emas.
                        icon: WatchStar(
                          active: inWatch,
                          inactiveColor: cs.onSurface,
                        ),
                        onPressed: () async {
                          inWatch
                              ? HapticFeedback.selectionClick()
                              : HapticFeedback.lightImpact();
                          try {
                            await context
                                .read<StocksProvider>()
                                .toggleWatchlist(
                                  widget.ticker,
                                  nowInWatchlist: inWatch,
                                );
                            // opsional: snackbar
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    inWatch
                                        ? 'Dihapus dari Watchlist'
                                        : 'Ditambahkan ke Watchlist',
                                  ),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    friendlyError(
                                      e,
                                      fallback: 'Gagal memperbarui Watchlist.',
                                    ),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      );
                    },
                  ),
                ],
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(8),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: cs.outline.withOpacity(.12),
                  ),
                ),
              ),

              // Skeleton juga di frame pertama (loadAll belum jalan) supaya data
              // ticker sebelumnya tidak sempat tampil. Begitu data siap,
              // skeleton memudar silang ke halaman asli.
              body: LoadingFade(
                loading: d == null && (_firstLoad || !mine),
                skeleton: const StockDetailSkeleton(),
                content: (context) => NestedScrollView(
                  controller: _outer,
                  headerSliverBuilder: (context, _) => [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: _StockHeader(
                              ticker: widget.ticker,
                              company: d?.companyName ?? widget.company,
                              price: (last ?? widget.price.toDouble()).toInt(),
                              // change: ((last ?? 0) - (prev ?? 0)).toInt(),
                              // changePct:
                              //     _safeChangePct(last, prev) ??
                              //     widget.changePct,
                              change: chg.toInt(),
                              changePct: pct,
                              logoUrl: widget.logoUrl,
                              freshness: FreshnessLabel(
                                offline: p.liveStatus.isOffline,
                                compute: (DateTime now) => freshnessLabel(
                                  status: p.liveStatus,
                                  stamp: p.liveStamp,
                                  nowUtc: now,
                                  priceShown: true,
                                ),
                              ),
                            ),
                          ),

                          // === segmented range (tetap) ===
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                            // Sorotan meluncur ke timeframe terpilih.
                            child: ChipSegmentRow(
                              items: _ranges,
                              selectedIndex: _rangeIndex,
                              onSelected: (i) {
                                setState(() => _rangeIndex = i);
                                // Data sahamnya sendiri belum termuat (dibuka
                                // saat putus): sekalian muat semuanya.
                                if (d == null) {
                                  _load();
                                  return;
                                }
                                final interval = _intervalForLabel(_ranges[i]);
                                final limit = _limitForLabel(_ranges[i]);
                                context
                                    .read<StockDetailProvider>()
                                    .fetchCandles(interval, limit: limit);
                              },
                            ),
                          ),
                          // === CHART (pakai pilihan indikatornya) ===
                          Padding(
                            // Supaya baris timeframe pas di tengah: 14 px ke
                            // harga di atasnya, 14 px ke yang terlihat di
                            // bawahnya, yaitu tepi kartu chart (mode gelap)
                            // atau ikonnya (mode terang: kartunya menyatu
                            // dengan latar).
                            padding: EdgeInsets.fromLTRB(
                              16,
                              cs.brightness == Brightness.dark ? 10 : 0,
                              16,
                              10,
                            ),
                            child: Builder(
                              builder: (context) {
                                if (p.candles.isNotEmpty) {
                                  // Meredup selama candle timeframe baru
                                  // dimuat (chart lama tetap terlihat).
                                  return AnimatedOpacity(
                                    opacity: p.loading ? .45 : 1,
                                    duration: const Duration(milliseconds: 200),
                                    child: _CandleChartCard(
                                      ticker: widget.ticker,
                                      // Candle terakhir ikut harga live bila memang bar yang sama
                                      candles: p.chartCandles,
                                      isUp: isUp,
                                      isCandle: _isCandle,
                                      currentRange: _chartRange(p),
                                      onToggleChartType: () {
                                        setState(() {
                                          _isCandle = !_isCandle;
                                        });
                                      },
                                      showVol: _sub == 'VOL',
                                      showRSI: _sub == 'RSI',
                                      showMACD: _sub == 'MACD',
                                      showMA: _overlay == 'MA',
                                      showEMA: _overlay == 'EMA',
                                      showBOLL: _overlay == 'BOLL',
                                    ),
                                  );
                                }

                                // Candle belum ada: sedang dimuat, gagal, atau memang kosong.
                                return Card(
                                  elevation: 0,
                                  color: cs.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: SizedBox(
                                    height: 220,
                                    child: ChartStatusView(
                                      loading: p.loading,
                                      error: p.error,
                                      onRetry: _load,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: _IndicatorToolbar(
                              overlaySelected: _overlay,
                              subSelected: _sub,
                              onOverlaySelect: (s) => setState(() {
                                _overlay = (_overlay == s) ? null : s;
                              }),
                              onSubSelect: (s) => setState(() {
                                _sub = (_sub == s) ? null : s;
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SliverToBoxAdapter(child: SizedBox(height: 12)),
                    // Absorber: isi tiap tab (lewat SliverOverlapInjector)
                    // dimulai di bawah strip tab tersemat, bukan di
                    // belakangnya.
                    SliverOverlapAbsorber(
                      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                        context,
                      ),
                      sliver: SliverPersistentHeader(
                        pinned: true,
                        delegate: _TabBarHeader(
                          TabBar(
                            isScrollable: false,
                            tabs: const [
                              Tab(text: 'Ringkasan'),
                              Tab(text: 'Key Statistics'),
                              Tab(text: 'Informasi Broker'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  // Tiga tab sungguhan dalam satu halaman. Tiap tab tetap
                  // hidup setelah dibuka (keep-alive): pindah tab tidak
                  // memuat ulang data, dan filter/tanggal Broker tersimpan.
                  // (Posisi gulir kembali ke atas karena header dibuka lagi
                  // saat pindah tab, lihat ExpandHeaderOnTabChange.)
                  // Geser kiri-kanan dimatikan supaya tidak bentrok dengan
                  // tabel broker yang digeser menyamping.
                  body: TabBarView(
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      KeepAliveTab(
                        index: 0,
                        child: _SummaryTab(
                          provider: p,
                          prevClose: prev,
                          open: open,
                          high: high,
                          low: low,
                        ),
                      ),
                      KeepAliveTab(
                        index: 1,
                        child: KeyStatisticsView(
                          ticker: widget.ticker,
                          nested: true,
                        ),
                      ),
                      // Broker: ringkasan 5 baris; tombol expand membuka
                      // Informasi Broker lengkap (keinginan tim).
                      const KeepAliveTab(index: 2, child: _BrokerTab()),
                    ],
                  ),
                ),
              ),
            );
            return RetryOnReconnect(
              connected: p.liveStatus == LiveStatus.connected,
              failed: mine && p.error != null,
              onRetry: _load,
              child: page,
            );
          },
        ),
      ),
    );
  }
}

double? _safeChangePct(double? last, double? prev) {
  if (last == null || prev == null || prev == 0) return null;
  return (last - prev) / prev * 100.0;
}

/* ===================== RINGKASAN DARI CANDLES ===================== */
class _SummaryFromCandles extends StatelessWidget {
  final List<CandleItem> candles;
  final double? prevClose;
  final double? fallbackOpen;
  final double? fallbackHigh;
  final double? fallbackLow;
  const _SummaryFromCandles({
    required this.candles,
    this.prevClose,
    this.fallbackOpen,
    this.fallbackHigh,
    this.fallbackLow,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final c = candles.isNotEmpty ? candles.last : null;

    final open = fallbackOpen ?? c?.open;
    final high = fallbackHigh ?? c?.high;
    final low = fallbackLow ?? c?.low;
    String n(num? v) => v == null ? '-' : v.toStringAsFixed(0);
    final market = MarketColors.of(context);
    Color? vsPrev(num? v) => v == null || prevClose == null
        ? null
        : market.forChange(v - prevClose!);

    Widget row(String k, String v, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              k,
              style: t.bodyMedium?.copyWith(
                color: cs.onSurface.withOpacity(.7),
              ),
            ),
          ),
          Text(
            v,
            style: t.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: color ?? cs.onSurface,
            ),
          ),
        ],
      ),
    );

    return Card(
      elevation: 0,
      color: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          row('Open', n(open)),
          Divider(height: 1, color: cs.outline.withOpacity(.12)),
          // Hijau/merah relatif ke Prev Closing (dulu High selalu hijau
          // dan Low selalu merah).
          row('High', n(high), color: vsPrev(high)),
          Divider(height: 1, color: cs.outline.withOpacity(.12)),
          row('Low', n(low), color: vsPrev(low)),
          Divider(height: 1, color: cs.outline.withOpacity(.12)),
          row('Prev Closing', n(prevClose)),
        ],
      ),
    );
  }
}

/* ---------- HEADER EMITEN ---------- */

class _StockHeader extends StatelessWidget {
  final String ticker, company;
  final int price, change;
  final double changePct;
  final String? logoUrl;

  /// Label kesegaran harga di bawah angka perubahan, di baris sendiri supaya label yang panjang
  /// tidak memotong nama perusahaan.
  final Widget? freshness;
  const _StockHeader({
    required this.ticker,
    required this.company,
    required this.price,
    required this.change,
    required this.changePct,
    this.logoUrl,
    this.freshness,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    final hasLogo = logoUrl != null && logoUrl!.isNotEmpty;

    final Widget header = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: cs.surfaceVariant,
          backgroundImage: logoUrl != null ? NetworkImage(logoUrl!) : null,
          onBackgroundImageError: hasLogo
              ? (err, stack) => debugPrint('Gagal load logo')
              : null,
          child: !hasLogo
              ? Text(
                  ticker.substring(0, 1),
                  style: t.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                  ),
                )
              : null,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ticker,
                style: t.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
              Text(
                company,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall?.copyWith(
                  color: cs.onSurface.withOpacity(.6),
                ),
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Harga live: angka bergulir searah perubahan dan latar berkedip
            // hijau/merah, sama seperti di Market. Digeser 4 px ke kanan
            // supaya angkanya tetap rata kanan dengan baris perubahan
            // (LivePriceText memberi padding untuk kotak kedipnya).
            Transform.translate(
              offset: const Offset(4, 0),
              child: LivePriceText(
                id: ticker,
                value: price.toDouble(),
                text: '$price',
                style: t.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
            ),
            // Perubahan 0: abu tanpa panah (dulu hijau "+0").
            PriceChange(
              change: change.toDouble(),
              pct: changePct,
              iconSize: 24,
              style: t.labelSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [header, ?freshness],
    );
  }
}

/* ---------- Chart, Segmented, Tabs ---------- */

/* ===================== BROKER TAB ===================== */

/// Pintu ke halaman Foreign Flow. Tidak memanggil server: datanya dimuat halaman itu sendiri.
class _ForeignFlowEntry extends StatelessWidget {
  const _ForeignFlowEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme t = Theme.of(context).textTheme;
    final BorderRadius radius = BorderRadius.circular(12);
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: .35),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: cs.outline.withValues(alpha: .15)),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: <Widget>[
              Icon(Icons.bar_chart_rounded, color: cs.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Foreign Flow', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      'Net beli dan jual asing per hari',
                      style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrokerTab extends StatefulWidget {
  const _BrokerTab({Key? key}) : super(key: key);
  @override
  State<_BrokerTab> createState() => _BrokerTabState();
}

class _BrokerTabState extends State<_BrokerTab> {
  // 0=Broker Summary, 1=Informasi Broker
  // int _mode = 1;
  // int _mode = 0;
  // 0=Semua, 1=Asing, 2=Domestik
  int _investor = 0;
  bool _net = true;

  DateTime? _tradeDate; // null => latest by server
  DateTime? _resolvedDate; // 👈 BARU: tanggal aktual dari response backend
  String _ticker = '';

  Future<List<BrokerSummaryRow>>? _futureRows;
  Map<String, String> _brokerCat = const {}; // CODE -> category

  // brand color (konsisten dgn halaman lain)

  // void collapseToInfo() {
  //   if (_mode != 1) setState(() => _mode = 1);
  // }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;

    // _ticker = (args?['ticker'] as String?) ?? '';
    // _futureRows ??= _load();
    // _warmBrokerCategories(); // fire & forget (untuk pewarnaan buyer)
    // ambil dari parent StockDetailPage
    final parent = context.findAncestorWidgetOfExactType<StockDetailPage>();

    if (_ticker.isEmpty) {
      _ticker = parent?.ticker ?? ''; // ✅ assign langsung, tanpa ??=
    }
    _futureRows ??= _load();
    _warmBrokerCategories(); // pewarnaan broker
  }

  Future<void> _warmBrokerCategories() async {
    try {
      final svc = context.read<StocksService>();
      // batas server 500
      final list = await svc.listBrokers(limit: 500);
      // final mapped = {
      //   for (final e in list)
      //     (e['code'] as String).toUpperCase(): (e['category'] as String? ?? ''),
      // };
      final mapped = {
        for (final e in list)
          (e['code'] as String).toUpperCase(): ((e['category'] as String? ?? '')
              .toLowerCase()),
      };
      if (mounted) setState(() => _brokerCat = mapped);
    } catch (_) {
      // diam-diam saja; pewarnaan fallback ke hijau angka
    }
  }

  // index dropdown -> jenis broker yang dikirim ke backend (broker_type)
  static String _brokerTypeKey(int index) => switch (index) {
    1 => 'foreign',
    2 => 'local',
    3 => 'bumn',
    _ => 'all',
  };

  Future<List<BrokerSummaryRow>> _load() async {
    final svc = context.read<StocksService>();
    final rows = await svc.fetchBrokerSummary(
      _ticker,
      tradeDate:
          _tradeDate, // null = backend yg resolve (coba hari ini dulu, else mundur)
      // Filter jenis BROKER (kategori di tabel brokers). Dulu dikirim sebagai "investor"
      // (jenis investor), jadi filter Lokal masih memuat broker asing seperti YU.
      brokerType: _brokerTypeKey(_investor),
      net: _net,
      limit: 300,
    );

    // 👇 simpan tanggal ASLI yang dipakai backend, biar label selalu sinkron
    if (mounted) {
      setState(() {
        _resolvedDate = rows.isNotEmpty ? rows.first.tradeDate : _tradeDate;
      });
    }
    return rows;
  }

  Future<void> _refresh() async {
    final f = _load();
    setState(() {
      _futureRows = f;
    });
    await f;
  }

  /// Tersambung lagi sesudah gagal memuat.
  void _retry() {
    _refresh().ignore(); // kalau gagal lagi, pesannya sudah ditampilkan FutureBuilder
    _warmBrokerCategories();
  }

  DateTime get _effectiveDate =>
      // _tradeDate ?? DateTime.now().subtract(const Duration(days: 1));
      _resolvedDate ?? _tradeDate ?? DateTime.now();

  String get _rangeLabel {
    final d = _effectiveDate;
    final s = DateFormat('dd MMM yy').format(d);
    return '$s - $s';
  }

  Color _buyerColor(String code, MarketColors m) {
    switch (_brokerCat[code.toUpperCase()]) {
      case 'local':
        return m.local;
      case 'foreign':
        return m.foreign;
      case 'bumn':
        return m.bumn;
      default:
        return m.up;
    }
  }

  Color _sellerColor(String code, MarketColors m) {
    switch (_brokerCat[code.toUpperCase()]) {
      case 'local':
        return m.local;
      case 'foreign':
        return m.foreign;
      case 'bumn':
        return m.bumn;
      default:
        return m.down;
    }
  }

  String _fmtNum(num? v) {
    if (v == null) return '-';
    return NumberFormat.compactCurrency(decimalDigits: 0, symbol: '').format(v);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    Widget netToggle() {
      return InkWell(
        onTap: () {
          setState(() => _net = !_net);
          _refresh();
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _net
                ? cs.primary.withOpacity(.12)
                : cs.surfaceVariant.withOpacity(.25),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _net
                  ? cs.primary.withOpacity(.30)
                  : cs.outline.withOpacity(.25),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _net ? Icons.toggle_on : Icons.toggle_off,
                size: 20,
                color: _net ? cs.primary : cs.onSurface.withOpacity(.5),
              ),
              const SizedBox(width: 4),
              Text(
                'Net',
                style: t.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: _net ? cs.primary : cs.onSurface.withOpacity(.75),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget investorDropdown() {
      const labels = {0: 'Semua Broker', 1: 'Asing', 2: 'Lokal', 3: 'BUMN'};
      return PopupMenuButton<int>(
        initialValue: _investor,
        onSelected: (v) {
          setState(() => _investor = v);
          _refresh();
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 0, child: Text('Semua Broker')),
          PopupMenuItem(value: 1, child: Text('Asing')),
          PopupMenuItem(value: 2, child: Text('Lokal')),
          PopupMenuItem(value: 3, child: Text('BUMN')),
        ],
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: cs.surfaceVariant.withOpacity(.25),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cs.outline.withOpacity(.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                labels[_investor] ?? 'Semua Broker',
                style: t.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface.withOpacity(.85),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.arrow_drop_down,
                size: 18,
                color: cs.onSurface.withOpacity(.6),
              ),
            ],
          ),
        ),
      );
    }

    Widget datePill() => OutlinedButton.icon(
      onPressed: () async {
        final today = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: _tradeDate ?? today.subtract(const Duration(days: 1)),
          firstDate: DateTime(today.year - 5),
          lastDate: today,
        );
        if (picked != null) {
          setState(() => _tradeDate = picked);
          _refresh();
        }
      },
      icon: const Icon(Icons.calendar_today, size: 16),
      label: Text(_rangeLabel, style: t.labelMedium),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    return FutureBuilder<List<BrokerSummaryRow>>(
      future: _futureRows,
      builder: (context, snap) {
        final loading = snap.connectionState == ConnectionState.waiting;
        final error = snap.hasError;
        final rows = snap.data ?? const <BrokerSummaryRow>[];

        final Widget content = TabListView(
          nested: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            _ForeignFlowEntry(
              onTap: () => Navigator.pushNamed(
                context,
                AppRoutes.foreignFlow,
                arguments: <String, dynamic>{
                  'ticker': _ticker,
                  'companyName':
                      context.findAncestorWidgetOfExactType<StockDetailPage>()?.company ?? '',
                },
              ),
            ),
            const SizedBox(height: 16),
            // ===== Baris: "Broker Summary" (teks statis) di kiri, "Lihat Daftar Broker" + tanggal di kanan =====
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Broker Summary',
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.daftarBroker),
                  style: TextButton.styleFrom(
                    padding:
                        EdgeInsets.zero, // 👈 BARU — hilangkan padding default
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Lihat Daftar Broker',
                    style: TextStyle(color: cs.primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                investorDropdown(),
                const SizedBox(width: 8),
                // netToggle(),
                Expanded(child: datePill()),
              ],
            ),
            const SizedBox(height: 8),
            // datePill(),
            // netToggle(),
            Align(
              alignment: Alignment.centerRight,
              child:
                  netToggle(), // 👈 dibungkus Align, biar ukurannya sekecil kontennya
            ),
            const SizedBox(height: 12),

            _summaryCard(
              context,
              rows,
              loading: loading,
              error: error,
              errorMessage: error
                  ? friendlyError(
                      snap.error,
                      fallback: 'Coba lagi beberapa saat lagi.',
                    )
                  : null,
              onRetry: _refresh,
            ),
          ],
        );
        // Selector, bukan context.select: ganti status koneksi tidak boleh
        // memanggil didChangeDependencies di atas (memuat daftar broker lagi).
        return Selector<StockDetailProvider, bool>(
          selector: (_, p) => p.liveStatus == LiveStatus.connected,
          builder: (_, connected, child) => RetryOnReconnect(
            connected: connected,
            failed: error && !loading,
            onRetry: _retry,
            child: child!,
          ),
          child: content,
        );
      },
    );
  }

  // ---------- Cards ----------

  Widget _summaryCard(
    BuildContext context,
    List<BrokerSummaryRow> rows, {
    required bool loading,
    required bool error,
    String? errorMessage,
    required Future<void> Function() onRetry,
  }) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final baseHead = t.labelLarge ?? t.bodyMedium ?? const TextStyle();
    final head = baseHead.copyWith(fontWeight: FontWeight.w700);

    const wCode = 46.0; // Lebar untuk kode (CC, AK)
    const wNum = 64.0; // Lebar untuk angka (1.37M, 5.03K)
    const gap = 16.0; // Jarak pembatas antara Buyer dan Seller
    const padH = 14.0; // Padding horizontal kiri-kanan

    // Total lebar konten = 364 (sangat pas untuk mayoritas layar HP modern)
    const totalWidth = (wCode * 2) + (wNum * 4) + gap + (padH * 2);

    Widget contentColumn() {
      if (loading) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: SizedBox(
            width: totalWidth - (padH * 2), // Sesuaikan lebar skeleton
            // Skeleton bersama (Shimmer + SkeletonBox): dulu kotak di sini
            // diwarnai surfaceContainerHighest, yang di tema app sama dengan
            // warna kartu, sehingga tabel tampak kosong selama memuat.
            child: Shimmer(
              child: Column(
                children: List.generate(
                  5,
                  (i) => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: SkeletonBox(height: 44, radius: 10),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      if (error) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
          child: SizedBox(
            width:
                MediaQuery.of(context).size.width - 60, // Biar tetep di tengah
            child: Column(
              children: [
                const Icon(Icons.warning_amber_rounded, size: 40),
                const SizedBox(height: 8),
                Text('Gagal memuat data', style: t.titleMedium),
                if (errorMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(errorMessage, textAlign: TextAlign.center),
                ],
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        );
      }

      final top = rows.take(5).toList(); // Batasi 5 baris saja untuk ringkasan
      if (top.isEmpty) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: Text('Tidak ada data')),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // --- HEADER TABEL ---
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: padH, vertical: 12),
            child: Row(
              children: [
                SizedBox(
                  width: wCode,
                  child: Center(
                    child: Text(_net ? 'Net Buy' : 'Buyer', style: head),
                  ), // 👈 diubah
                ),
                SizedBox(
                  width: wNum,
                  child: Center(
                    child: Text(_net ? 'Net Lot' : 'B.Lot', style: head),
                  ), // 👈 diubah
                ),
                SizedBox(
                  width: wNum,
                  child: Center(child: Text('B.Avg', style: head)), // tetap
                ),

                const SizedBox(width: gap),

                SizedBox(
                  width: wCode,
                  child: Center(
                    child: Text(_net ? 'Net Sell' : 'Seller', style: head),
                  ), // 👈 diubah
                ),
                SizedBox(
                  width: wNum,
                  child: Center(
                    child: Text(_net ? 'Net Lot' : 'S.Lot', style: head),
                  ), // 👈 diubah
                ),
                SizedBox(
                  width: wNum,
                  child: Center(child: Text('S.Avg', style: head)), // tetap
                ),
              ],
            ),
          ),

          // --- DIVIDER ATAS ---
          Container(
            height: 1,
            width: totalWidth,
            color: cs.outline.withOpacity(.12),
          ),

          // --- BODY ROWS ---
          ...top.asMap().entries.map((entry) {
            final i = entry.key;
            final r = entry.value;

            final buyerNumStyle = t.bodyMedium?.copyWith(
              color: MarketColors.of(context).up,
              fontWeight: FontWeight.w700,
            );
            final sellerNumStyle = t.bodyMedium?.copyWith(
              color: MarketColors.of(context).down,
              fontWeight: FontWeight.w700,
            );
            // Baris muncul bertahap dari atas setiap data baru tiba (dibuka
            // pertama kali, ganti filter/tanggal, Net), karena saat memuat
            // tabel diganti skeleton sehingga barisnya dibuat ulang.
            return StaggerIn(
              index: i,
              offset: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: padH,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        // SISI BUYER
                        SizedBox(
                          width: wCode,
                          child: Center(
                            // Dibungkus Center
                            child: Text(
                              r.buyerCode,
                              style: t.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: _buyerColor(
                                  r.buyerCode,
                                  MarketColors.of(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: wNum,
                          child: Center(
                            // Angka B.Lot fix warna HIJAU
                            child: Text(_fmtNum(r.bLot), style: buyerNumStyle),
                          ),
                        ),
                        SizedBox(
                          width: wNum,
                          child: Center(
                            // Angka B.Avg fix warna HIJAU
                            child: Text(
                              formatPriceFull(r.bAvg),
                              style: buyerNumStyle,
                            ),
                          ),
                        ),

                        const SizedBox(width: gap),

                        // SISI SELLER
                        SizedBox(
                          width: wCode,
                          child: Center(
                            // Dibungkus Center
                            child: Text(
                              r.sellerCode,
                              style: t.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: _sellerColor(
                                  r.sellerCode,
                                  MarketColors.of(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: wNum,
                          child: Center(
                            // Angka S.Lot fix warna MERAH
                            child: Text(_fmtNum(r.sLot), style: sellerNumStyle),
                          ),
                        ),
                        SizedBox(
                          width: wNum,
                          child: Center(
                            // Angka S.Avg fix warna MERAH
                            child: Text(
                              formatPriceFull(r.sAvg),
                              style: sellerNumStyle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // --- DIVIDER BAWAH ---
                  if (i != top.length - 1)
                    Container(
                      height: 1,
                      width: totalWidth,
                      color: cs.outline.withOpacity(.06),
                    ),
                ],
              ),
            );
          }).toList(),
        ],
      );
    }

    return Card(
      elevation: 0,
      color: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          // BUNGKUS TABEL DENGAN HORIZONTAL SCROLL
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics:
                const BouncingScrollPhysics(), // Scroll halus gaya iOS/Android
            child: contentColumn(),
          ),

          // TOMBOL EXPAND TETAP DI TENGAH (Di luar area scroll)
          if (!loading && !error && rows.isNotEmpty) ...[
            Divider(height: 1, color: cs.outline.withOpacity(.12)),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
              child: IconButton(
                onPressed: () async {
                  final parent = context
                      .findAncestorWidgetOfExactType<StockDetailPage>();
                  // Harga sama dengan header detail (live kalau ada), bukan
                  // harga dari daftar saham saat halaman dibuka.
                  final p = context.read<StockDetailProvider>();
                  final d =
                      p.detail?.ticker.toUpperCase() == _ticker.toUpperCase()
                      ? p.detail
                      : null;
                  final last =
                      p.liveLast ?? d?.lastPrice ?? parent?.price.toDouble();
                  final prev = d?.prevClose;
                  final res = await Navigator.pushNamed(
                    context,
                    AppRoutes.brokerInfo,
                    arguments: {
                      'ticker': _ticker,
                      'companyName': parent?.company ?? '',
                      'logoUrl': parent?.logoUrl ?? '',
                      'price': last,
                      'change':
                          p.liveChangePoint ??
                          (last != null && prev != null
                              ? last - prev
                              : parent?.change),
                      'changePct':
                          p.liveChangePct ??
                          _safeChangePct(last, prev) ??
                          parent?.changePct,
                      'tradeDate':
                          _resolvedDate ??
                          _tradeDate, // 👈 pakai hasil fix sebelumnya juga
                      'brokerType': _brokerTypeKey(_investor),
                      'net': _net,
                    },
                  );
                  if (!context.mounted) return;
                  // Tab yang dipilih di halaman Informasi Broker penuh.
                  final tabs = DefaultTabController.maybeOf(context);
                  if (tabs == null) return;
                  if (res == 0) {
                    tabs.animateTo(0);
                  } else if (res == 1) {
                    tabs.animateTo(1); // Key Statistics kini tab sungguhan
                  }
                },
                icon: Icon(Icons.expand_more, color: cs.primary),
                tooltip: 'Lihat broker summary lengkap',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/* ---------- Pinned TabBar (Sliver header) ---------- */

class _TabBarHeader extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;
  _TabBarHeader(this._tabBar);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: _tabBar,
    );
  }

  @override
  double get maxExtent => _tabBar.preferredSize.height;
  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  bool shouldRebuild(covariant _TabBarHeader oldDelegate) => false;
}

class _CandleChartCard extends StatefulWidget {
  final String ticker;
  final List<CandleItem> candles;
  final bool isUp;
  final bool isCandle;
  final VoidCallback onToggleChartType;
  final bool showVol;
  final bool showMA;
  final bool showEMA;
  final bool showBOLL; // NEW
  final bool showRSI; // NEW
  final bool showMACD;
  final String currentRange;

  const _CandleChartCard({
    required this.ticker,
    required this.candles,
    required this.isUp,
    required this.isCandle,
    required this.onToggleChartType,
    required this.currentRange,
    this.showVol = false,
    this.showMA = false,
    this.showEMA = false,
    this.showBOLL = false,
    this.showRSI = false,
    this.showMACD = false,
  });

  @override
  State<_CandleChartCard> createState() => _CandleChartCardState();
}

class _CandleChartCardState extends State<_CandleChartCard> {
  late final TrackballBehavior _trackball;
  late final ZoomPanBehavior _zoomPan;
  int? _selectedIndex;
  bool _boxOnRight = false;
  Timer? _resetTimer;
  List<CandleItem> _lastRaw = [];
  bool _lastIsIntraday = false;

  /// Candle pertama dan terakhir yang tampil di chart [chart], ikut geseran dan zoom.
  ({Key chart, int first, int last})? _shown;

  @override
  void initState() {
    super.initState();
    _trackball = TrackballBehavior(
      enable: true,
      activationMode: ActivationMode.longPress,
      lineType: TrackballLineType.vertical,
      lineColor: Colors.grey.withOpacity(.6),
      lineWidth: 1,
      tooltipSettings: const InteractiveTooltip(enable: false),
      markerSettings: const TrackballMarkerSettings(
        markerVisibility: TrackballVisibilityMode.visible,
        height: 10,
        width: 10,
        borderWidth: 2,
        color: Colors.white,
      ),
    );
    _zoomPan = ZoomPanBehavior(
      enablePinching: true,
      enablePanning: true,
      zoomMode: ZoomMode.x,
    );
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  void _scheduleReset() {
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _selectedIndex = null);
    });
  }

  String _fmtVolume(num? v) {
    if (v == null) return '-';
    final val = v.toDouble();
    if (val >= 1e9) return '${(val / 1e9).toStringAsFixed(2)}B';
    if (val >= 1e6) return '${(val / 1e6).toStringAsFixed(2)}M';
    if (val >= 1e3) return '${(val / 1e3).toStringAsFixed(2)}K';
    return val.toStringAsFixed(0);
  }

  String _fmtNum(num? v) => v == null ? '-' : v.toStringAsFixed(0);

  List<double> _ema(List<double> values, int period) {
    if (values.length < period) return [];
    final k = 2 / (period + 1);
    final out = <double>[];
    double prev = values.take(period).reduce((a, b) => a + b) / period;
    out.add(prev);
    for (int i = period; i < values.length; i++) {
      prev = values[i] * k + prev * (1 - k);
      out.add(prev);
    }
    return out;
  }

  /// Rata-rata [period] nilai terakhir. Seperti [_ema], nilai ke-0 milik data ke-(period - 1).
  List<double> _sma(List<double> values, int period) {
    final out = <double>[];
    double sum = 0;
    for (int i = 0; i < values.length; i++) {
      sum += values[i];
      if (i >= period) sum -= values[i - period];
      if (i >= period - 1) out.add(sum / period);
    }
    return out;
  }

  /// Pita (bawah, atas) Bollinger seperti yang digambar Syncfusion: simpangan tiap harga dihitung
  /// dari rata-rata pada candle-nya sendiri.
  (List<double>, List<double>) _bollinger(List<double> closes, int period) {
    final lower = <double>[], upper = <double>[];
    final middle = _sma(closes, period);
    if (middle.isEmpty) return (lower, upper);
    double squared(int i) =>
        math.pow(closes[i] - middle[math.max(0, i - period + 1)], 2).toDouble();
    double sum = 0;
    for (int i = 0; i < closes.length; i++) {
      sum += squared(i);
      if (i >= period) sum -= squared(i - period);
      if (i < period - 1) continue;
      final spread = 2 * math.sqrt(math.max(0, sum / period));
      lower.add(middle[i - period + 1] - spread);
      upper.add(middle[i - period + 1] + spread);
    }
    return (lower, upper);
  }

  /// Bagian [line] yang tampil di candle [first] sampai [last]; nilai ke-0 milik candle ke-[start].
  List<double> _between(List<double> line, int start, int first, int last) =>
      <double>[
        for (int i = math.max(first, start); i <= last; i++) line[i - start],
      ];

  /// Nilai garis MA/EMA/BOLL yang tampil di candle [first] sampai [last].
  List<double> _overlayValues(List<CandleItem> raw, int first, int last) {
    final closes = raw.map((c) => c.close!).toList();
    if (widget.showMA) return _between(_sma(closes, 14), 13, first, last);
    if (widget.showEMA) return _between(_ema(closes, 14), 13, first, last);
    if (!widget.showBOLL) return const <double>[];
    final (lower, upper) = _bollinger(closes, 20);
    return <double>[
      ..._between(lower, 19, first, last),
      ..._between(upper, 19, first, last),
    ];
  }

  /// Skala harga, volume, dan MACD untuk candle [first] sampai [last]. Candle lama di luar layar
  /// bisa jauh lebih tinggi atau rendah, dan membuat yang tampil jadi gepeng.
  ({
    ({double min, double max, double interval}) price,
    double lowestLabel,
    double maxVolume,
    (double, double) macd,
  })
  _scale(List<CandleItem> raw, int first, int last) {
    double low = double.infinity, high = -double.infinity, maxVolume = 0;
    for (final d in raw.getRange(first, last + 1)) {
      low = math.min(low, d.low!.toDouble());
      high = math.max(high, d.high!.toDouble());
      maxVolume = math.max(maxVolume, (d.volume ?? 0).toDouble());
    }
    // Garis indikator di sumbu harga juga tidak boleh terpotong.
    for (final value in _overlayValues(raw, first, last)) {
      low = math.min(low, math.max(0, value));
      high = math.max(high, value);
    }
    final price = priceAxisBounds(
      low,
      high,
      bottomSpace: widget.showVol || widget.showRSI || widget.showMACD,
    );
    return (
      price: price,
      lowestLabel: (low / price.interval).ceil() * price.interval,
      maxVolume: maxVolume,
      macd: widget.showMACD ? _macdRange(raw, first, last) : (0, 1),
    );
  }

  /// Balikin (min, max) dari MACD line + signal + histogram yang tampil di candle [first] sampai
  /// [last], buat nentuin skala axis.
  (double, double) _macdRange(List<CandleItem> raw, int first, int last) {
    final closes = raw.map((c) => (c.close ?? 0).toDouble()).toList();
    if (closes.length < 35) return (-1, 1); // data kurang, kasih default aman

    final ema12 = _ema(closes, 12);
    final ema26 = _ema(closes, 26);
    final offset =
        ema12.length - ema26.length; // ema12 lebih panjang, samain panjangnya
    final macdLine = <double>[];
    for (int i = 0; i < ema26.length; i++) {
      macdLine.add(ema12[i + offset] - ema26[i]);
    }
    final signal = _ema(macdLine, 9);
    final sigOffset = macdLine.length - signal.length;
    final hist = <double>[];
    for (int i = 0; i < signal.length; i++) {
      hist.add(macdLine[i + sigOffset] - signal[i]);
    }

    final all = [
      0.0, // batang histogramnya berdiri di garis nol
      ..._between(macdLine, 25, first, last),
      ..._between(signal, 33, first, last),
      ..._between(hist, 33, first, last),
    ];
    return (
      all.reduce((a, b) => a < b ? a : b),
      all.reduce((a, b) => a > b ? a : b),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final market = MarketColors.of(context);
    final upColor = market.up;
    final downColor = market.down;
    final gridColor = cs.outline.withOpacity(.15);
    final chartColor = widget.isUp ? upColor : downColor;

    // Dipakai semua lapisan chart (harga, volume, indikator) supaya selesai bersamaan; yang tidak
    // disetel memakai bawaan Syncfusion, 1,5 detik.
    final double animationMs = MediaQuery.disableAnimationsOf(context)
        ? 0
        : 450;

    DateTime _fixTime(DateTime dt) {
      final u = dt.toUtc();
      return DateTime(u.year, u.month, u.day, u.hour, u.minute);
    }

    // 1) Saring data yang valid
    List<CandleItem> raw = widget.candles
        .where(
          (c) =>
              c.open != null &&
              c.high != null &&
              c.low != null &&
              c.close != null,
        )
        .toList();

    if (raw.isEmpty) return const SizedBox(height: 220);

    // ==============================================================
    // 2) KUNCI X-AXIS BERDASARKAN RANGE TERPILIH
    // ==============================================================
    final range = widget.currentRange;
    // final isIntraday = (range == '1D' || range.endsWith('m') || range == '1H');
    final isIntraday = (range.endsWith('m') || range == '1H');

    DateTime xMin = _fixTime(raw.first.ts);
    DateTime xMax = _fixTime(raw.last.ts);
    DateTime visibleMin;

    if (!xMax.isAfter(xMin)) {
      xMax = xMin.add(const Duration(hours: 1));
    }

    if (isIntraday) {
      // Frame awal = candle hari ini saja. Candle hari-hari sebelumnya tetap masuk series
      // (bisa digeser) supaya indikator punya warm-up dan langsung tampil seperti Volume.
      final DateTime latest = _fixTime(raw.last.ts);
      visibleMin = _fixTime(
        raw
            .firstWhere(
              (CandleItem c) => DateUtils.isSameDay(_fixTime(c.ts), latest),
            )
            .ts,
      );
    } else if (range == '1W') {
      // 👇 GANTI: frame awal nampilin 52 candle TERAKHIR
      // data yang di-fetch tetap penuh (~104 candle / 2 tahun), sisanya diakses lewat geser
      const framePoints = 52;
      visibleMin = raw.length > framePoints
          ? _fixTime(raw[raw.length - framePoints].ts)
          : xMin;
    } else if (range == '1M') {
      // 👇 GANTI: frame awal nampilin 12 candle TERAKHIR
      const framePoints = 12;
      visibleMin = raw.length > framePoints
          ? _fixTime(raw[raw.length - framePoints].ts)
          : xMin;
    } else {
      // Historical harian
      visibleMin = xMax.subtract(const Duration(days: 90));
    }

    if (visibleMin.isBefore(xMin)) {
      visibleMin = xMin;
    }

    // ==============================================================
    // 3) HITUNG INTERVAL & Y-AXIS
    // ==============================================================
    // Index candle pertama di frame awal.
    final int visibleStart = raw
        .indexWhere((CandleItem c) => !_fixTime(c.ts).isBefore(visibleMin))
        .clamp(0, raw.length - 1);

    // initialVisibleMinimum/Maximum hanya dipakai saat chart dibuat; key baru
    // tiap data dimuat ulang (ganti ticker/timeframe) supaya frame awal ikut reset.
    // Update harga live tidak mengubah key, jadi geseran user tidak ter-reset.
    final Key chartKey = ValueKey<(String, String, DateTime, int)>((
      widget.ticker,
      range,
      raw.first.ts,
      raw.length,
    ));
    if (_shown?.chart != chartKey) {
      _shown = (chart: chartKey, first: visibleStart, last: raw.length - 1);
    }
    final scale = _scale(raw, _shown!.first, _shown!.last);
    final (macdMin, macdMax) = scale.macd;

    _lastRaw = raw;
    _lastIsIntraday = isIntraday;

    final double _visibleMinIndex = visibleStart.toDouble();
    final double _visibleMaxIndex = (raw.length - 1).toDouble();
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: cs.surface,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          widget.isCandle
                              ? Icons.show_chart
                              : Icons.candlestick_chart,
                          color: cs.onSurface.withOpacity(.6),
                          size: 20,
                        ),
                        onPressed: widget.onToggleChartType,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.open_in_full,
                          color: cs.onSurface.withOpacity(.6),
                          size: 18,
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => TradingViewChartPage(
                              source: StockChartDataSource(
                                context.read<StockDetailProvider>(),
                                widget.ticker,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // === CHART UTAMA ===
                SizedBox(
                  // height: widget.showVol ? 280 : 200,
                  height: (widget.showVol || widget.showRSI || widget.showMACD)
                      ? 280
                      : 200,
                  child: SfCartesianChart(
                    key: chartKey,
                    onActualRangeChanged: (ActualRangeChangedArgs args) {
                      if (args.axisName != 'primaryXAxis') return;
                      final int last = raw.length - 1;
                      // Dibulatkan: candle yang baru terlihat tepinya juga ikut.
                      _shown = (
                        chart: chartKey,
                        first: (args.visibleMin as num).round().clamp(0, last),
                        last: (args.visibleMax as num).round().clamp(0, last),
                      );
                      if (_scale(raw, _shown!.first, _shown!.last) == scale) return;
                      // Dipanggil di tengah layout: baru boleh digambar ulang sesudah frame ini.
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() {});
                      });
                    },
                    plotAreaBorderWidth: 0,
                    backgroundColor: Colors.transparent,
                    primaryXAxis: NumericAxis(
                      isVisible: false,
                      rangePadding: ChartRangePadding.none,
                      // minimum: isIntraday ? xMin : null,
                      // maximum: isIntraday ? xMax : null,
                      minimum: 0, // 👈 BARU: batas mutlak kiri
                      maximum: (raw.length - 1).toDouble(),
                      initialVisibleMinimum: _visibleMinIndex,
                      initialVisibleMaximum: _visibleMaxIndex,
                    ),
                    primaryYAxis: NumericAxis(
                      axisLabelFormatter: (AxisLabelRenderDetails details) {
                        // sembunyikan label di zona volume (area kosong bawah)
                        if ((widget.showVol ||
                                widget.showRSI ||
                                widget.showMACD) &&
                            details.value < scale.lowestLabel) {
                          return ChartAxisLabel(
                            '',
                            const TextStyle(color: Colors.transparent),
                          );
                        }
                        // Harga saham bulat: tampilkan tanpa desimal
                        return ChartAxisLabel(
                          details.value.toStringAsFixed(0),
                          details.textStyle,
                        );
                      },
                      opposedPosition: true,
                      axisLine: const AxisLine(width: 0),
                      majorTickLines: const MajorTickLines(width: 0),
                      majorGridLines: MajorGridLines(
                        color: gridColor,
                        width: 1,
                      ),
                      labelStyle: const TextStyle(fontSize: 10),

                      rangePadding: ChartRangePadding.none,
                      minimum: scale.price.min,
                      maximum: scale.price.max,
                      interval: scale.price.interval,
                      plotOffset: 0,
                    ),
                    axes: <ChartAxis>[
                      NumericAxis(
                        name: 'indi',
                        opposedPosition: true,
                        // isVisible: false,
                        isVisible: widget.showRSI,
                        labelPosition: ChartDataLabelPosition.inside,
                        // 👇 BARU: RSI (0-100 fix) didorong ke area bawah, proporsional kayak volume
                        minimum: widget.showRSI
                            ? 0
                            : widget.showMACD
                            ? macdMin - (macdMax - macdMin) * 0.1
                            : null,
                        maximum: widget.showRSI
                            ? 320
                            : widget.showMACD
                            ? macdMin +
                                  (macdMax - macdMin) *
                                      4 // 👈 kuncinya: stretch 4x biar data cuma "makan" 25% bawah
                            : null,
                        interval: widget.showRSI ? 20 : null,
                        labelStyle: const TextStyle(fontSize: 10),
                        axisLine: const AxisLine(width: 0),
                        majorTickLines: const MajorTickLines(width: 0),
                        majorGridLines: const MajorGridLines(
                          width: 0,
                        ), // 👈 BARU: matiin grid sendiri (biar gak dobel sama grid harga)
                        axisLabelFormatter: (AxisLabelRenderDetails details) {
                          // 👇 BARU: buat RSI, sembunyikan angka di atas 100 (itu cuma zona "padding" biar RSI kecil di layar)
                          if (widget.showRSI && details.value > 100) {
                            return ChartAxisLabel(
                              '',
                              const TextStyle(color: Colors.transparent),
                            );
                          }
                          if (widget.showMACD) {
                            return ChartAxisLabel(
                              details.value.toStringAsFixed(0),
                              details.textStyle,
                            );
                          }
                          return ChartAxisLabel(
                            details.text,
                            details.textStyle,
                          );
                        },
                        rangePadding: ChartRangePadding.none,
                        plotBands: widget.showRSI
                            ? <PlotBand>[
                                PlotBand(
                                  isVisible: true,
                                  start: 80,
                                  end: 100,
                                  color: downColor.withOpacity(
                                    0.08,
                                  ), // merah tipis, zona overbought
                                ),
                                PlotBand(
                                  isVisible: true,
                                  start: 0,
                                  end: 20,
                                  color: upColor.withOpacity(
                                    0.08,
                                  ), // hijau tipis, zona oversold
                                ),
                              ]
                            : <PlotBand>[],
                      ),
                      NumericAxis(
                        name: 'volAxis',
                        isVisible: false,
                        minimum: 0,
                        // dikali 4 supaya bar volume cuma "mengisi" ~25% tinggi bawah chart
                        maximum: scale.maxVolume > 0
                            ? scale.maxVolume * 3.2
                            : 1,
                        rangePadding: ChartRangePadding.none,
                      ),
                      NumericAxis(
                        name: 'volXAxis',
                        isVisible: false,
                        minimum: 0,
                        maximum: (raw.length - 1).toDouble(),
                        rangePadding: ChartRangePadding.none,
                        initialVisibleMinimum: _visibleMinIndex, // 👈 BARU
                        initialVisibleMaximum: _visibleMaxIndex,
                      ),
                    ],
                    trackballBehavior: _trackball,
                    zoomPanBehavior: _zoomPan,
                    series: <CartesianSeries<dynamic, num>>[
                      //VOLUME
                      if (widget.showVol)
                        ColumnSeries<CandleItem, num>(
                          name: 'volume',
                          dataSource: raw,
                          xValueMapper: (d, i) => i,
                          yValueMapper: (d, _) =>
                              (d.volume ?? 0).toDouble().abs(),
                          xAxisName: 'volXAxis',
                          yAxisName: 'volAxis',
                          width: 0.7,
                          spacing: 0,
                          animationDuration: animationMs,
                          enableTooltip: false,
                          pointColorMapper: (d, _) {
                            final cl = (d.close ?? 0), op = (d.open ?? cl);
                            return cl >= op
                                ? upColor.withOpacity(.35)
                                : downColor.withOpacity(.35);
                          },
                        ),
                      // Indikator hanya bisa membaca seri candle. Di mode garis candle-nya tetap
                      // ada, tapi tidak terlihat dan tidak ikut ditahan.
                      CandleSeries<CandleItem, num>(
                        key: ValueKey<String>('candle ${widget.isCandle}'),
                        enableTooltip: true,
                        enableTrackball: widget.isCandle,
                        opacity: widget.isCandle ? 1 : 0,
                        name: 'price',
                        dataSource: raw,
                        xValueMapper: (d, i) => i,
                        lowValueMapper: (d, _) => d.low,
                        highValueMapper: (d, _) => d.high,
                        openValueMapper: (d, _) => d.open,
                        closeValueMapper: (d, _) => d.close,
                        width: 0.7,
                        spacing: 0,
                        bullColor: upColor,
                        bearColor: downColor,
                        enableSolidCandles: true,
                        animationDuration: animationMs,
                      ),
                      if (!widget.isCandle)
                        AreaSeries<CandleItem, num>(
                          enableTooltip: true,
                          name: 'line',
                          dataSource: raw,
                          xValueMapper: (d, i) => i,
                          yValueMapper: (d, _) => d.close,
                          borderColor: chartColor,
                          borderWidth: 2.5,
                          gradient: LinearGradient(
                            colors: [
                              chartColor.withOpacity(0.35),
                              chartColor.withOpacity(0.01),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          animationDuration: animationMs,
                        ),
                    ],
                    indicators: <TechnicalIndicator<dynamic, num>>[
                      if (widget.showMA)
                        SmaIndicator<dynamic, num>(
                          seriesName: 'price',
                          period: 14,
                          animationDuration: animationMs,
                        ),
                      if (widget.showEMA)
                        EmaIndicator<dynamic, num>(
                          seriesName: 'price',
                          period: 14,
                          animationDuration: animationMs,
                        ),
                      if (widget.showBOLL)
                        BollingerBandIndicator<dynamic, num>(
                          seriesName: 'price',
                          period: 20,
                          standardDeviation: 2,
                          animationDuration: animationMs,
                        ),
                      if (widget.showRSI)
                        RsiIndicator<dynamic, num>(
                          seriesName: 'price',
                          period: 14,
                          yAxisName: 'indi',
                          overbought:
                              80, // 👈 BARU: eksplisit, garis atas (merah)
                          oversold:
                              20, // 👈 BARU: eksplisit, garis bawah (hijau)
                          showZones: true,
                          animationDuration: animationMs,
                        ),
                      if (widget.showMACD)
                        MacdIndicator<dynamic, num>(
                          seriesName: 'price',
                          shortPeriod: 12,
                          longPeriod: 26,
                          period: 9,
                          yAxisName: 'indi',
                          animationDuration: animationMs,
                        ),
                    ],
                    onTrackballPositionChanging: (args) {
                      final info = args.chartPointInfo;
                      debugPrint(
                        'TRACKBALL => seriesIndex=${info.seriesIndex} '
                        'seriesName=${info.series?.name} '
                        'dataPointIndex=${info.dataPointIndex} '
                        'raw.length=${raw.length}',
                      );

                      if (info.series?.name != 'price' &&
                          info.series?.name != 'line') {
                        return;
                      }

                      final i = info.dataPointIndex;
                      if (i != null && i >= 0 && i < raw.length) {
                        debugPrint('  -> setState _selectedIndex = $i');
                        setState(() {
                          _selectedIndex = i;
                          // kalau candle di paruh KIRI layar → box tampil di KANAN, dan sebaliknya
                          _boxOnRight = i < (_shown!.first + _shown!.last) / 2;
                        });
                        _scheduleReset();
                      } else {
                        debugPrint('  -> SKIP (i out of range or null)');
                      }
                    },
                  ),
                ),

                // === CHART VOLUME DI BAWAH ===
              ],
            ),
          ),
          // 👇 BOX INFO OHLCV MANUAL (pengganti builder trackball)
          if (_selectedIndex != null &&
              _selectedIndex! >= 0 &&
              _selectedIndex! < _lastRaw.length)
            Positioned(
              top: 8,
              left: _boxOnRight ? null : 12,
              right: _boxOnRight ? 12 : null,
              child: IgnorePointer(
                child: Builder(
                  builder: (context) {
                    final cur = _lastRaw[_selectedIndex!];
                    // Candle menit = waktu sungguhan, ditampilkan dalam WIB. Candle harian ke atas =
                    // tanggal bursa tanpa zona, dipakai apa adanya.
                    final dateLabel = _lastIsIntraday
                        ? DateFormat(
                            'dd MMM yyyy, HH:mm',
                          ).format(toWib(cur.ts))
                        : DateFormat('dd MMM yyyy').format(cur.ts);

                    Widget row(String k, String v, {Color? color}) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1.5),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 48,
                            child: Text(
                              k,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          Text(
                            v,
                            style: TextStyle(
                              color: color ?? Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    );

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black38,
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            dateLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 4),
                          // High/Low bukan naik/turun: tanpa warna.
                          row('High', _fmtNum(cur.high)),
                          row('Low', _fmtNum(cur.low)),
                          row('Open', _fmtNum(cur.open)),
                          row('Close', _fmtNum(cur.close)),
                          row('Volume', _fmtVolume(cur.volume)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          if (widget.showRSI)
            const Positioned(
              left: 18,
              bottom: 100, // sesuaikan biar pas di pojok kiri-atas panel RSI
              child: IgnorePointer(
                child: Text(
                  'RSI (14)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.blueAccent,
                  ),
                ),
              ),
            ),

          //for future
          // if (widget.showRSI && lastRsiValue != null)
          //   Positioned(
          //     right: 4,
          //     bottom: 20, // sesuaikan juga biar sejajar posisi ujung garis
          //     child: IgnorePointer(
          //       child: Container(
          //         padding: const EdgeInsets.symmetric(
          //           horizontal: 5,
          //           vertical: 2,
          //         ),
          //         decoration: BoxDecoration(
          //           color: Colors.blueAccent,
          //           borderRadius: BorderRadius.circular(4),
          //         ),
          //         child: Text(
          //           lastRsiValue.toStringAsFixed(1),
          //           style: const TextStyle(
          //             fontSize: 10,
          //             fontWeight: FontWeight.w700,
          //             color: Colors.white,
          //           ),
          //         ),
          //       ),
          //     ),
          //   ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  static const _minH = 32.0; // dari 36
  static const _minW = 62.0; // sedikit lebih sempit
  static const _iconW = 14.0;
  static const _gap = 4.0;
  static const _duration = Duration(milliseconds: 260);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: selected ? cs.primary : cs.onSurface,
    );

    return Semantics(
      button: true,
      toggled: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: _duration,
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          constraints: const BoxConstraints(minWidth: _minW, minHeight: _minH),
          decoration: BoxDecoration(
            color: selected ? cs.primary.withOpacity(.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? cs.primary.withOpacity(.30)
                  : cs.outline.withOpacity(.25),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Penentu ukuran (tak terlihat): selebar versi aktif, supaya chip
              // tidak melebar/menyempit dan baris tidak ikut bergeser.
              Opacity(
                opacity: 0,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: _iconW + _gap),
                    Text(label, style: style),
                  ],
                ),
              ),
              // Isi yang terlihat, selalu di tengah: tidak aktif = teks saja;
              // aktif = centang tumbuh dari kiri (sedikit memantul), teks bergeser.
              TweenAnimationBuilder<double>(
                tween: Tween(end: selected ? 1 : 0),
                duration: _duration,
                curve: selected ? Curves.easeOutBack : Curves.easeInCubic,
                builder: (context, v, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Align+widthFactor: lebar mengikuti ikon × v (tinggi tetap
                    // setinggi ikon). Jangan OverflowBox — ia memakai tinggi
                    // maksimum parent dan bisa tak terhingga di toolbar ini.
                    Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: v.clamp(0.0, 1.0),
                      child: Padding(
                        padding: const EdgeInsets.only(right: _gap),
                        child: Opacity(
                          opacity: v.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: v.clamp(0.0, 1.2),
                            child: Icon(
                              Icons.check,
                              size: _iconW,
                              color: cs.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    AnimatedDefaultTextStyle(
                      duration: _duration,
                      style: style ?? const TextStyle(),
                      child: Text(label),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IndicatorToolbar extends StatelessWidget {
  final String? overlaySelected;
  final String? subSelected;
  final ValueChanged<String> onOverlaySelect;
  final ValueChanged<String> onSubSelect;

  const _IndicatorToolbar({
    required this.overlaySelected,
    required this.subSelected,
    required this.onOverlaySelect,
    required this.onSubSelect,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withOpacity(.25)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // kiri: overlay
            _Pill(
              label: 'MA',
              selected: overlaySelected == 'MA',
              onTap: () => onOverlaySelect('MA'),
            ),
            const SizedBox(width: 8),
            _Pill(
              label: 'EMA',
              selected: overlaySelected == 'EMA',
              onTap: () => onOverlaySelect('EMA'),
            ),
            const SizedBox(width: 8),
            _Pill(
              label: 'BOLL',
              selected: overlaySelected == 'BOLL',
              onTap: () => onOverlaySelect('BOLL'),
            ),

            const SizedBox(width: 12),
            const _VDivider(), // | pemisah
            const SizedBox(width: 12),

            // kanan: sub chart
            _Pill(
              label: 'VOL',
              selected: subSelected == 'VOL',
              onTap: () => onSubSelect('VOL'),
            ),
            const SizedBox(width: 8),
            _Pill(
              label: 'RSI',
              selected: subSelected == 'RSI',
              onTap: () => onSubSelect('RSI'),
            ),
            const SizedBox(width: 8),
            _Pill(
              label: 'MACD',
              selected: subSelected == 'MACD',
              onTap: () => onSubSelect('MACD'),
            ),
          ],
        ),
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  static const double _height = 18;

  const _VDivider();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.outline.withOpacity(.25);
    return SizedBox(
      height: _height,
      child: Center(
        child: Container(width: 1, height: _height, color: c),
      ),
    );
  }
}

class _SummaryTab extends StatelessWidget {
  final StockDetailProvider provider;
  final double? prevClose, open, high, low;

  const _SummaryTab({
    required this.provider,
    this.prevClose,
    this.open,
    this.high,
    this.low,
  });

  @override
  Widget build(BuildContext context) {
    // final cs = Theme.of(context).colorScheme;
    return TabListView(
      nested: true,
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      children: [
        /// === Existing candle summary ===
        _SummaryFromCandles(
          candles: provider.candles,
          prevClose: prevClose,
          fallbackOpen: open,
          fallbackHigh: high,
          fallbackLow: low,
        ),

        const SizedBox(height: 12),
      ],
    );
  }
}
