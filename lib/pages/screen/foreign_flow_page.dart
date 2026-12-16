import 'package:cuan_app/components/chart_toggle.dart';
import 'package:cuan_app/components/chip_segment_row.dart';
import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/foreign_domestic_card.dart';
import 'package:cuan_app/components/foreign_flow_card.dart';
import 'package:cuan_app/components/foreign_flow_chart.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/model/foreign_flow.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/utils/foreign_flow_view.dart';
import 'package:cuan_app/utils/rupiah_compact.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

/// Foreign Flow satu saham (desain 11): kartu satu tanggal, grafik net asing harian dengan garis
/// harga, dan tabel harian. Data akhir hari pasar reguler.
///
/// Argumen rute: `{'ticker': String, 'companyName': String}`.
///
/// Hemat kuota: seri dimuat sekali saat halaman dibuka, ganti rentang tidak memanggil server, dan
/// rincian satu tanggal diminta paling banyak sekali selama halaman hidup (kecuali yang gagal).
class ForeignFlowPage extends StatefulWidget {
  const ForeignFlowPage({super.key});

  @override
  State<ForeignFlowPage> createState() => _ForeignFlowPageState();
}

class _ForeignFlowPageState extends State<ForeignFlowPage> {
  String? _ticker;

  ForeignFlowSeries? _series;
  Map<DateTime, ForeignFlowRow> _byDate = const <DateTime, ForeignFlowRow>{};

  /// Seri gagal dimuat selagi belum ada data untuk ditampilkan.
  Object? _error;

  ForeignFlowRange _range = ForeignFlowRange.m1;
  DateTime? _selected;

  /// Kartu Foreign-Domestic menampilkan volume, bukan nilai rupiah.
  bool _showVolume = false;

  /// Grafik menampilkan candle harga dan garis Foreign Flow, bukan batang net asing.
  bool _showCandles = false;

  // Rincian per tanggal selama halaman hidup.
  final Map<DateTime, ForeignFlowDay> _days = <DateTime, ForeignFlowDay>{};
  final Map<DateTime, String> _dayErrors = <DateTime, String>{};
  final Set<DateTime> _dayLoading = <DateTime>{};

  // F. Buy dan F. Sell untuk tabel, diminta hanya untuk baris yang sedang dibangun (tampil di layar
  // ditambah sedikit di bawahnya), paling banyak 10 tanggal per permintaan, sekali per halaman hidup.
  final Map<DateTime, ForeignFlowDay> _buySell = <DateTime, ForeignFlowDay>{};
  final Set<DateTime> _buySellLoading = <DateTime>{};
  final Set<DateTime> _buySellFailed = <DateTime>{};
  final Set<DateTime> _onScreen = <DateTime>{};
  bool _buySellScheduled = false;

  /// Naik setiap seri dimuat ulang: jawaban tabel dari muatan sebelumnya diabaikan.
  int _buySellGen = 0;

  final _HScrollGroup _hScroll = _HScrollGroup();

  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ticker != null) return;
    final Map<String, dynamic>? args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    _ticker = args?['ticker'] as String? ?? '';
    _loadSeries();
  }

  /// Memuat seri. Tidak pernah berjalan dua sekaligus: muatan pertama, "Coba lagi" (hanya ada di
  /// layar galat), dan tarik untuk segarkan (CuanRefresh menolak tarikan selagi memuat).
  Future<void> _loadSeries() async {
    final StocksService svc = context.read<StocksService>();
    try {
      final ForeignFlowSeries series = await svc.fetchForeignFlow(_ticker!);
      if (!mounted) return;
      final Map<DateTime, ForeignFlowRow> byDate = <DateTime, ForeignFlowRow>{
        for (final ForeignFlowRow row in series.rows) row.date: row,
      };
      setState(() {
        _series = series;
        _byDate = byDate;
        // Awalnya baris terbaru seluruh seri; sesudah muat ulang tanggal terpilih dipertahankan.
        if (!byDate.containsKey(_selected)) {
          _selected = series.rows.isEmpty ? null : series.rows.last.date;
        }
        // Muat ulang: rincian yang disimpan dikosongkan supaya ikut diminta lagi. Catatan gagal
        // tidak perlu dikosongkan: tanggal yang gagal memang selalu diminta ulang saat dipilih.
        _days.clear();
        _buySell.clear();
        _buySellLoading.clear();
        _buySellFailed.clear();
        _buySellGen++;
      });
      _scheduleBuySell();
      final DateTime? selected = _selected;
      if (selected != null) _loadDay(selected);
    } catch (e) {
      if (!mounted) return;
      if (_series != null) {
        // Data lama masih tampil: beri tahu supaya tidak dikira sudah yang terbaru.
        showRefreshFailed(context, friendlyError(e));
      } else {
        setState(() => _error = e);
      }
    }
  }

  void _retry() {
    setState(() => _error = null); // kembali ke kerangka muat
    _loadSeries();
  }

  /// Rincian satu tanggal. Yang sudah ada atau sedang diminta tidak diminta lagi; yang gagal boleh.
  Future<void> _loadDay(DateTime date) async {
    if (_days.containsKey(date) || _dayLoading.contains(date)) return;
    final StocksService svc = context.read<StocksService>();
    setState(() {
      _dayErrors.remove(date);
      _dayLoading.add(date);
    });
    try {
      final ForeignFlowDay day = await svc.fetchForeignFlowDay(_ticker!, date);
      if (!mounted) return;
      setState(() {
        _dayLoading.remove(date);
        _days[date] = day;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dayLoading.remove(date);
        _dayErrors[date] = friendlyError(e);
      });
    }
  }

  void _rowShown(DateTime date) {
    _onScreen.add(date);
    _scheduleBuySell();
  }

  void _rowHidden(DateTime date) => _onScreen.remove(date);

  /// Minta F. Buy/F. Sell sesudah frame ini. Selagi halaman bergulir tidak diminta dulu (baris yang
  /// hanya dilewati tidak perlu memakan kuota); akhir guliran memintanya lewat [_onScroll].
  void _scheduleBuySell() {
    if (_buySellScheduled) return;
    _buySellScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _buySellScheduled = false;
      if (!mounted) return;
      if (_scroll.hasClients && _scroll.position.isScrollingNotifier.value) return;
      _loadBuySell();
    });
  }

  void _loadBuySell() {
    final List<DateTime> wanted = <DateTime>[
      for (final DateTime d in _onScreen)
        if (!_buySell.containsKey(d) && !_buySellLoading.contains(d)) d,
    ]..sort((DateTime a, DateTime b) => b.compareTo(a)); // terbaru dulu
    if (wanted.isEmpty) return;
    setState(() {
      _buySellLoading.addAll(wanted);
      _buySellFailed.removeAll(wanted);
    });
    for (int i = 0; i < wanted.length; i += _buySellChunk) {
      final int end = i + _buySellChunk < wanted.length ? i + _buySellChunk : wanted.length;
      _fetchBuySell(wanted.sublist(i, end));
    }
  }

  Future<void> _fetchBuySell(List<DateTime> dates) async {
    final int gen = _buySellGen;
    final StocksService svc = context.read<StocksService>();
    try {
      final List<ForeignFlowDay> got = await svc.fetchForeignFlowBuySell(_ticker!, dates);
      if (!mounted || gen != _buySellGen) return;
      setState(() {
        _buySellLoading.removeAll(dates);
        // Tanggal yang tidak ada di jawaban dianggap tanpa data, supaya tidak diminta berulang.
        for (final DateTime d in dates) {
          _buySell[d] = ForeignFlowDay(date: d);
        }
        for (final ForeignFlowDay day in got) {
          _buySell[day.date] = day;
        }
      });
    } catch (_) {
      if (!mounted || gen != _buySellGen) return;
      setState(() {
        _buySellLoading.removeAll(dates);
        _buySellFailed.addAll(dates);
      });
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.horizontal) return _hScroll.onScroll(n);
    if (n is ScrollEndNotification && n.depth == 0) _loadBuySell();
    return false;
  }

  /// Teks sel F. Buy atau F. Sell: angka, "…" selagi belum dijawab, "–" kalau tidak ada atau gagal.
  String? _buySellValue(DateTime date, {required bool buy}) {
    final ForeignFlowDay? day = _buySell[date];
    if (day == null) return null;
    return switch (buy ? day.foreignBuy : day.foreignSell) {
      final double v => formatRupiahCompact(v, decimals: 2),
      null => _none,
    };
  }

  void _select(DateTime date) {
    setState(() => _selected = date);
    _loadDay(date);
    _showCard();
  }

  /// Kartu ada di puncak halaman, biasanya sudah tergulir keluar layar saat tabel terlihat: kembali
  /// ke sana supaya rincian tanggal yang baru dipilih langsung tampak.
  void _showCard() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  static String _footer(DateTime? asOf) {
    const String base = 'Data akhir hari, pasar reguler.';
    if (asOf == null) return base;
    return '$base Diperbarui ${DateFormat('dd MMM yy').format(toWib(asOf))}, ${formatWibClock(asOf)}';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final String ticker = _ticker ?? '';
    return Scaffold(
      appBar: AppBar(
        // Di layar sempit judul mengecil, bukan terpotong: kode sahamnya harus tetap terbaca.
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('Foreign Flow · $ticker'),
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(0.5),
          child: Divider(height: 1, color: cs.outline.withValues(alpha: .12)),
        ),
      ),
      body: SafeArea(top: false, child: _body()),
    );
  }

  Widget _body() {
    final ForeignFlowSeries? series = _series;
    if (series == null) {
      final Object? error = _error;
      if (error == null) return const _PageSkeleton();
      return ErrorState(
        title: 'Gagal memuat foreign flow',
        message: friendlyError(error),
        onRetry: _retry,
      );
    }
    return CuanRefresh(
      onRefresh: _loadSeries,
      child: series.rows.isEmpty
          ? EmptyState(
              icon: Icons.bar_chart_rounded,
              title: 'Belum ada data foreign flow untuk saham ini.',
              message: _footer(series.asOf),
            )
          : _content(series),
    );
  }

  Widget _content(ForeignFlowSeries series) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme t = theme.textTheme;
    final DateFormat dateFormat = DateFormat('dd MMM yy');

    final List<ForeignFlowPoint> view = foreignFlowView(series.rows, _range, series.lastDay);
    final DateTime selected = _selected ?? series.rows.last.date;
    final ForeignFlowRow selectedRow = _byDate[selected] ?? series.rows.last;
    // Belum ada jawaban dan belum gagal = masih (atau segera) dimuat.
    final bool dayLoading = !_days.containsKey(selected) && !_dayErrors.containsKey(selected);
    final ForeignFlowDay? day = _days[selected];
    final bool hasSplit = (day?.value?.total ?? 0) > 0 || (day?.volume?.total ?? 0) > 0;
    final String rangeText =
        '${dateFormat.format(foreignFlowRangeStart(_range, series.lastDay))} – '
        '${dateFormat.format(series.lastDay)}';

    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ForeignFlowCard(
                  date: selected,
                  net: selectedRow.net,
                  day: day,
                  loading: dayLoading,
                  error: _dayErrors[selected],
                  onRetry: () => _loadDay(selected),
                ),
                if (dayLoading) ...const <Widget>[
                  SizedBox(height: 12),
                  Shimmer(
                    child: SkeletonBox(
                      key: ValueKey<String>('fd-skeleton'),
                      height: ForeignDomesticCard.usualHeight,
                      radius: 12,
                    ),
                  ),
                ] else if (hasSplit) ...<Widget>[
                  const SizedBox(height: 12),
                  ForeignDomesticCard(
                    date: selected,
                    value: day?.value,
                    volume: day?.volume,
                    showVolume: _showVolume,
                    onShowVolume: (bool show) => setState(() => _showVolume = show),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Net Foreign Flow',
                            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(rangeText, style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ChartToggle(
                      options: const <({IconData icon, String tooltip})>[
                        (icon: Icons.bar_chart_rounded, tooltip: 'Grafik batang net asing'),
                        (icon: Icons.candlestick_chart_rounded, tooltip: 'Grafik harga dan Foreign Flow'),
                      ],
                      selected: _showCandles ? 1 : 0,
                      onChanged: (int i) => setState(() => _showCandles = i == 1),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ChipSegmentRow(
                  items: <String>[for (final ForeignFlowRange r in ForeignFlowRange.values) r.label],
                  selectedIndex: _range.index,
                  // Ganti rentang hanya memotong seri yang sudah ada: tanpa permintaan ke server.
                  onSelected: (int i) => setState(() => _range = ForeignFlowRange.values[i]),
                ),
                const SizedBox(height: 12),
                if (view.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      'Tidak ada transaksi asing pada rentang ini.',
                      textAlign: TextAlign.center,
                      style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  )
                else ...<Widget>[
                  ForeignFlowChart(
                    points: _showCandles
                        ? foreignFlowView(series.rows, _range, series.lastDay, candles: series.candles)
                        : view,
                    showCandles: _showCandles,
                  ),
                  const SizedBox(height: 16),
                  _TableHeader(hScroll: _hScroll),
                ],
              ],
            ),
          ),
        ),
        if (view.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.builder(
              itemCount: view.length,
              itemBuilder: (BuildContext context, int i) {
                final ForeignFlowPoint point = view[view.length - 1 - i]; // terbaru di atas
                final bool failed = _buySellFailed.contains(point.date);
                return _FlowRow(
                  key: ValueKey<String>(
                    'foreign-flow-row-${DateFormat('yyyy-MM-dd').format(point.date)}',
                  ),
                  point: point,
                  dateText: dateFormat.format(point.date),
                  buyText: _buySellValue(point.date, buy: true) ?? (failed ? _none : _pending),
                  sellText: _buySellValue(point.date, buy: false) ?? (failed ? _none : _pending),
                  selected: point.date == selected,
                  hScroll: _hScroll,
                  onShown: _rowShown,
                  onHidden: _rowHidden,
                  onTap: () => _select(point.date),
                );
              },
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Text(
              _footer(series.asOf),
              style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ),
      ],
    ),
    );
  }
}

const int _buySellChunk = 10; // batas backend per permintaan
const String _pending = '…';
const String _none = '–';

/// Menyatukan geseran ke kanan semua baris tabel dan judulnya: tiap baris punya guliran sendiri
/// (baris dibangun malas oleh SliverList), dan geseran satu baris disalin ke yang lain.
class _HScrollGroup {
  double _offset = 0;
  final Set<ScrollController> _controllers = <ScrollController>{};

  ScrollController attach() {
    final ScrollController c = ScrollController(initialScrollOffset: _offset);
    _controllers.add(c);
    return c;
  }

  void detach(ScrollController c) {
    _controllers.remove(c);
    c.dispose();
  }

  bool onScroll(ScrollNotification n) {
    if (n is! ScrollUpdateNotification) return false;
    final double px = n.metrics.pixels;
    if (px == _offset) return false; // salinan dari baris lain, atau tidak bergeser
    _offset = px;
    for (final ScrollController c in _controllers) {
      if (c.hasClients && c.offset != px) c.jumpTo(px);
    }
    return false;
  }
}

/// Kolom angka yang bisa digeser ke kanan. Lebar kolom tetap; di layar lebar melebar mengisi ruang.
class _MoneyColumns extends StatefulWidget {
  const _MoneyColumns({required this.group, required this.children});

  final _HScrollGroup group;
  final List<Widget> children;

  @override
  State<_MoneyColumns> createState() => _MoneyColumnsState();
}

class _MoneyColumnsState extends State<_MoneyColumns> {
  late final ScrollController _controller = widget.group.attach();

  @override
  void dispose() {
    widget.group.detach(_controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      const double minWidth = _moneyWidth * 3 + _gap * 2;
      return SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: box.maxWidth > minWidth ? box.maxWidth : minWidth,
          child: Row(
            children: <Widget>[
              for (final (int i, Widget child) in widget.children.indexed) ...<Widget>[
                if (i > 0) const SizedBox(width: _gap),
                Expanded(child: child),
              ],
            ],
          ),
        ),
      );
    },
  );
}

// Lebar kolom tabel: Tanggal tetap di kiri; F. Buy, F. Sell, Net Foreign bisa digeser ke kanan.
const double _dateWidth = 72;
const double _moneyWidth = 88; // 72 + 3 x 88 + 2 x 8 muat di HP 411dp; yang lebih sempit digeser
const double _gap = 8;

/// Satu sel tabel. Teks yang tidak muat mengecil, bukan terpotong atau meluber.
class _Cell extends StatelessWidget {
  const _Cell(this.text, {required this.style, this.end = true});

  final String text;
  final TextStyle? style;
  final bool end;

  @override
  Widget build(BuildContext context) => Align(
    alignment: end ? Alignment.centerRight : Alignment.centerLeft,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, style: style),
    ),
  );
}

class _TableHeader extends StatelessWidget {
  const _TableHeader({required this.hScroll});

  final _HScrollGroup hScroll;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextStyle? style = theme.textTheme.labelMedium?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: FontWeight.w700,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.outline.withValues(alpha: .15))),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(width: _dateWidth, child: _Cell('Tanggal', style: style, end: false)),
          const SizedBox(width: _gap),
          Expanded(
            child: _MoneyColumns(
              group: hScroll,
              children: <Widget>[
                _Cell('F. Buy', style: style),
                _Cell('F. Sell', style: style),
                _Cell('Net Foreign', style: style),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Baris tabel harian. Diketuk: kartu di atas pindah ke tanggal ini. Saat dibangun dan dibuang,
/// halaman diberi tahu supaya F. Buy/F. Sell hanya diminta untuk baris yang tampil.
class _FlowRow extends StatefulWidget {
  const _FlowRow({
    super.key,
    required this.point,
    required this.dateText,
    required this.buyText,
    required this.sellText,
    required this.selected,
    required this.hScroll,
    required this.onShown,
    required this.onHidden,
    required this.onTap,
  });

  final ForeignFlowPoint point;
  final String dateText;
  final String buyText;
  final String sellText;
  final bool selected;
  final _HScrollGroup hScroll;
  final ValueChanged<DateTime> onShown;
  final ValueChanged<DateTime> onHidden;
  final VoidCallback onTap;

  @override
  State<_FlowRow> createState() => _FlowRowState();
}

class _FlowRowState extends State<_FlowRow> {
  @override
  void initState() {
    super.initState();
    widget.onShown(widget.point.date);
  }

  @override
  void dispose() {
    widget.onHidden(widget.point.date);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ForeignFlowPoint point = widget.point;
    final bool selected = widget.selected;
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final MarketColors market = MarketColors.of(context);
    final TextStyle? base = theme.textTheme.bodyMedium;
    final BorderRadius radius = BorderRadius.circular(8);
    // Angka berwarna; "…" dan "–" abu-abu.
    TextStyle? buySellStyle(String text, Color color) => base?.copyWith(
      color: text == _pending || text == _none ? cs.onSurfaceVariant : color,
      fontWeight: FontWeight.w600,
    );

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? cs.primary.withValues(alpha: .10) : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: _dateWidth,
                    child: _Cell(
                      widget.dateText,
                      end: false,
                      style: base?.copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
                    ),
                  ),
                  const SizedBox(width: _gap),
                  Expanded(
                    child: _MoneyColumns(
                      group: widget.hScroll,
                      children: <Widget>[
                        _Cell(widget.buyText, style: buySellStyle(widget.buyText, market.up)),
                        _Cell(widget.sellText, style: buySellStyle(widget.sellText, market.down)),
                        _Cell(
                          formatRupiahCompact(point.net, withSign: true, decimals: 2),
                          style: base?.copyWith(
                            color: market.forChange(point.net),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kerangka satu halaman selagi seri pertama dimuat.
class _PageSkeleton extends StatelessWidget {
  const _PageSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat foreign flow',
    child: const Shimmer(
      child: SingleChildScrollView(
        physics: NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SkeletonBox(height: 190, radius: 12),
            SizedBox(height: 20),
            Align(alignment: Alignment.centerLeft, child: SkeletonBox(width: 160, height: 18)),
            SizedBox(height: 10),
            SkeletonBox(height: 32, radius: 8),
            SizedBox(height: 12),
            ChartSkeleton(height: 220, withShimmer: false),
            SizedBox(height: 16),
            SkeletonBox(height: 20),
            SizedBox(height: 12),
            SkeletonBox(height: 20),
            SizedBox(height: 12),
            SkeletonBox(height: 20),
          ],
        ),
      ),
    ),
  );
}
