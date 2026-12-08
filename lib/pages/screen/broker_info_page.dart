import 'package:cuan_app/utils/number_format.dart';
import 'package:cuan_app/data/model/broker_summary_row.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/loading_fade.dart';
import 'package:cuan_app/components/tab_list_view.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

/// Informasi Broker sebagai halaman sendiri (rute `brokerInfo`). Di halaman
/// detail saham, isi yang sama tampil sebagai tab sungguhan lewat
/// [BrokerSummaryView].
class BrokerInfoPage extends StatelessWidget {
  const BrokerInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final ticker = args?['ticker'] as String? ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          ticker.isEmpty ? 'Informasi Broker' : 'Informasi Broker • $ticker',
        ),
        centerTitle: false,
      ),
      body: BrokerSummaryView(
        ticker: ticker,
        initialNet: args?['net'] as bool? ?? false,
        initialBrokerType: args?['brokerType'] as String? ?? 'all',
        initialTradeDate: args?['tradeDate'] as DateTime?,
        refreshable: true,
      ),
    );
  }
}

/// Broker summary lengkap: filter jenis broker, Net, tanggal, dan tabel
/// semua broker.
class BrokerSummaryView extends StatefulWidget {
  const BrokerSummaryView({
    super.key,
    required this.ticker,
    this.initialNet = false,
    this.initialBrokerType = 'all',
    this.initialTradeDate,
    this.refreshable = false,
    this.nested = false,
  });

  /// Tampil sebagai tab di dalam NestedScrollView (lihat [TabListView]).
  final bool nested;

  final String ticker;
  final bool initialNet;
  final String initialBrokerType;
  final DateTime? initialTradeDate;

  /// Tarik untuk memuat ulang. Mati di tab detail saham: di dalam
  /// NestedScrollView tarikan di atas sudah dipakai header (harga + chart).
  final bool refreshable;

  @override
  State<BrokerSummaryView> createState() => _BrokerSummaryViewState();
}

class _BrokerSummaryViewState extends State<BrokerSummaryView> {
  late DateTime? _tradeDate = widget.initialTradeDate;
  // jenis broker: all | foreign | local | bumn
  late String _brokerType = widget.initialBrokerType;
  late bool _net = widget.initialNet;
  Future<_BrokerPageData>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<_BrokerPageData> _load() async {
    final svc = context.read<StocksService>();

    // 1) panggil service satu-satu, biar type aman
    final rows = await svc.fetchBrokerSummary(
      widget.ticker,
      tradeDate: _tradeDate, // <--- Cukup kirim null kalau user ga milih
      // Filter jenis BROKER (kategori di tabel brokers). Dulu dikirim sebagai "investor"
      // (jenis investor), jadi filter Lokal masih memuat broker asing seperti YU.
      brokerType: _brokerType,
      net: _net,
      limit: 300,
    );
    print('broker rows length = ${rows.length}'); // <<< cek di log

    // PANGGILAN svc.detailRaw DIHAPUS UNTUK MENGHEMAT KUOTA INVEZGO!

    // 2) Tarik data Master Broker untuk Legend Warna
    // Ini aman & gratis karena backend lu narik langsung dari DB Lokal, bukan Invezgo
    final brokers = await svc.listBrokers(limit: 500);
    final catMap = <String, String>{};
    for (final e in brokers) {
      final code = e['code'] as String?;
      final cat = e['category'] as String?;
      if (code != null && cat != null) {
        catMap[code.toUpperCase()] = cat;
      }
    }
    return _BrokerPageData(rows, catMap);
  }

  Future<void> _refresh() async {
    final f = _load();
    setState(() {
      _future = f;
    });
    await f;
  }

  String _fmtNum(num? v) {
    if (v == null) return '-';
    return NumberFormat.compactCurrency(decimalDigits: 0, symbol: '').format(v);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_BrokerPageData>(
      future: _future,
      builder: (ctx, snap) {
        // Ganti filter/tanggal/Net: FutureBuilder tetap membawa data lama
        // selama memuat, jadi filter tetap di tempat; hanya tabel yang
        // diganti skeleton. Skeleton penuh hanya saat belum ada data sama
        // sekali.
        final waiting = snap.connectionState == ConnectionState.waiting;
        return LoadingFade(
          loading: waiting && !snap.hasData,
          skeleton: const _TableSkeleton(),
          content: (context) => _content(context, snap, waiting),
        );
      },
    );
  }

  Widget _content(
    BuildContext context,
    AsyncSnapshot<_BrokerPageData> snap,
    bool waiting,
  ) {
    final t = Theme.of(context).textTheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (snap.hasError) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.warning_amber_rounded, size: 40),
            const SizedBox(height: 8),
            Text(
              'Gagal memuat data broker',
              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text('${snap.error}', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }

    final data = snap.data!;
    final rows = data.rows;
    // final detail = data.detail;
    final brokerCat = data.brokerCategory;

    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (widget.nested) ...nestedTabInjector(context),
        SliverPersistentHeader(
          pinned: true,
          delegate: _PinnedHeader(
            height:
                120, // 2 baris (pill filter; Net + tanggal) + ruang cadangan untuk font besar
            child: Container(
              color: Theme.of(context).scaffoldBackgroundColor,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                // mainAxisSize: MainAxisSize.min,
                children: [
                  // ===== BARIS 1: filter jenis broker (4 pill selalu muat satu baris) =====
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (label, key) in const [
                        ('Semua', 'all'),
                        ('Asing', 'foreign'),
                        ('Lokal', 'local'),
                        ('BUMN', 'bumn'),
                      ])
                        _pill(context, label, key, _brokerType == key, () {
                          setState(() => _brokerType = key);
                          _refresh();
                        }),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // ===== BARIS 2: toggle Net (kiri) + date picker (kanan) =====
                  Row(
                    children: [
                      netToggle(context),
                      const Spacer(),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(
                          _tradeDate == null &&
                                  rows.isNotEmpty &&
                                  rows.first.tradeDate != null
                              ? DateFormat(
                                  'dd MMM yy',
                                ).format(rows.first.tradeDate!)
                              : _tradeDate == null
                              ? 'Terbaru'
                              : DateFormat('dd MMM yy').format(_tradeDate!),
                        ),
                        onPressed: () async {
                          final today = DateTime.now();
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _tradeDate ?? today,
                            firstDate: DateTime(today.year - 5),
                            lastDate: today,
                          );
                          if (picked != null) {
                            setState(() => _tradeDate = picked);
                            _refresh();
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!waiting && rows.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text('Tidak ada data', style: t.bodyMedium)),
          )
        else
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 76),
              // Tabel lama memudar ke skeleton, lalu tabel baru
              // masuk dengan baris bertahap. Kunci per hasil muat
              // supaya barisnya dibuat ulang (dan beranimasi lagi).
              child: AnimatedSwitcher(
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, ?current],
                ),
                child: waiting
                    ? const _InlineTableSkeleton(key: ValueKey('loading'))
                    : _BrokerSummaryTable(
                        key: ObjectKey(data),
                        rows: rows,
                        format: _fmtNum,
                        brokerCategory: brokerCat,
                        net: _net,
                      ),
              ),
            ),
          ),
      ],
    );
    return widget.refreshable
        ? CuanRefresh(onRefresh: _refresh, child: scroll)
        : scroll;
  }

  Widget _pill(
    BuildContext context,
    String label,
    String key,
    bool selected,
    VoidCallback onTap,
  ) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return ChoiceChip(
      label: Text(
        label,
        style: t.labelMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
      checkmarkColor: cs.primary,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? cs.outline : cs.outline.withOpacity(.35),
        ),
      ),
      backgroundColor: Colors.transparent,
      selectedColor: cs.primary.withOpacity(.12),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
    );
  }

  Widget netToggle(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return InkWell(
      onTap: () {
        setState(() => _net = !_net);
        _refresh();
      },
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        height: 32,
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
              size: 18,
              color: _net ? cs.primary : cs.onSurface.withOpacity(.5),
            ),
            const SizedBox(width: 4),
            Text(
              'Net',
              style: t.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: _net ? cs.primary : cs.onSurface.withOpacity(.75),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrokerPageData {
  final List<BrokerSummaryRow> rows;
  // final Map<String, dynamic> detail;
  final Map<String, String> brokerCategory;
  _BrokerPageData(this.rows, this.brokerCategory);
}

class _PinnedHeader extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;
  _PinnedHeader({required this.height, required this.child});
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => child;
  @override
  // Isi header (pill terpilih, Net, tanggal) berubah tanpa halaman dibuat
  // ulang, jadi harus ikut dibangun ulang.
  bool shouldRebuild(covariant _PinnedHeader oldDelegate) =>
      oldDelegate.child != child || oldDelegate.height != height;
}

class _TableSkeleton extends StatelessWidget {
  const _TableSkeleton();
  @override
  Widget build(BuildContext context) {
    return const SkeletonList(
      label: 'Memuat data broker',
      count: 10,
      padding: EdgeInsets.fromLTRB(12, 12, 12, 20),
      item: Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: SkeletonBox(height: 56, radius: 12),
      ),
    );
  }
}

/// Skeleton di tempat tabel saat filter/tanggal/Net diganti.
class _InlineTableSkeleton extends StatelessWidget {
  const _InlineTableSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat data broker',
    child: Shimmer(
      child: Column(
        children: [
          for (var i = 0; i < 8; i++)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: SkeletonBox(height: 44, radius: 10),
            ),
        ],
      ),
    ),
  );
}

const _localColor = Color(0xFFFFC107);
const _foreignColor = Color(0xFFD32F2F);
const _bumnColor = Color(0xFF00BCD4);

class _BrokerSummaryTable extends StatelessWidget {
  final List<BrokerSummaryRow> rows;
  final String Function(num?) format;
  final Map<String, String> brokerCategory;
  final bool net;
  const _BrokerSummaryTable({
    super.key,
    required this.rows,
    required this.format,
    required this.brokerCategory,
    this.net = false,
  });

  /// Baris yang bisa terlihat di layar pertama (30, cukup untuk layar
  /// tertinggi) muncul bertahap; sisanya (bisa sampai 300) tampil biasa
  /// tanpa controller animasi. Batas yang terlalu kecil membuat baris bawah
  /// yang terlihat tampil duluan.
  static Widget _staggered(int i, Widget row) => i < 30
      ? StaggerIn(
          index: i,
          offset: 8,
          step: const Duration(milliseconds: 30),
          child: row,
        )
      : row;

  Color _buyerColor(String code, ColorScheme cs) {
    final cat = brokerCategory[code.toUpperCase()];
    switch (cat) {
      case 'local':
        return _localColor;
      case 'foreign':
        return _foreignColor;
      case 'bumn':
        return _bumnColor;
      default:
        return Colors.greenAccent;
    }
  }

  Color _sellerColor(String code, ColorScheme cs) {
    final cat = brokerCategory[code.toUpperCase()];
    switch (cat) {
      case 'local':
        return _localColor;
      case 'foreign':
        return _foreignColor;
      case 'bumn':
        return _bumnColor;
      default:
        return Colors.redAccent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    const wCode = 48.0;
    const wNum = 72.0;
    const pad = EdgeInsets.symmetric(horizontal: 12, vertical: 10);

    final headStyle = t.labelLarge?.copyWith(fontWeight: FontWeight.w700);
    final buyerNumStyle = t.bodyMedium?.copyWith(
      color: Colors.greenAccent,
      fontWeight: FontWeight.w700,
    );
    final sellerStyle = t.bodyMedium?.copyWith(
      color: Colors.redAccent,
      fontWeight: FontWeight.w700,
    );

    return Card(
      elevation: 0,
      color: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Scrollbar(
        thumbVisibility: false,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 600),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: wCode,
                        child: Text(
                          net ? 'Net Buy' : 'Buyer',
                          style: headStyle,
                        ),
                      ),
                      SizedBox(
                        width: wNum,
                        child: Center(
                          child: Text(
                            net ? 'Net Val' : 'B.Val',
                            style: headStyle,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: wNum,
                        child: Center(
                          child: Text(
                            net ? 'Net Lot' : 'B.Lot',
                            style: headStyle,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: wNum,
                        child: Center(child: Text('B.Avg', style: headStyle)),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: wCode,
                        child: Center(
                          child: Text(
                            net ? 'Net Sell' : 'Seller',
                            style: headStyle,
                          ),
                        ), // 👈 diubah
                      ),
                      SizedBox(
                        width: wNum,
                        child: Center(
                          child: Text(
                            net ? 'Net Val' : 'S.Val',
                            style: headStyle,
                          ),
                        ), // 👈 diubah
                      ),
                      SizedBox(
                        width: wNum,
                        child: Center(
                          child: Text(
                            net ? 'Net Lot' : 'S.Lot',
                            style: headStyle,
                          ),
                        ), // 👈 diubah
                      ),
                      // FIX 3: Menambahkan Header S.Avg yang kelupaan
                      SizedBox(
                        width: wNum,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text('S.Avg', style: headStyle),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: cs.outline.withOpacity(.12)),
                for (int i = 0; i < rows.length; i++)
                  _staggered(
                    i,
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          color: i.isEven
                              ? cs.surface
                              : cs.surfaceVariant.withOpacity(.06),
                          padding: pad,
                          child: Row(
                            children: [
                              // --- DATA BUYER ---
                              SizedBox(
                                width: wCode,
                                child: Text(
                                  rows[i].buyerCode,
                                  style: t.bodyMedium?.copyWith(
                                    color: _buyerColor(rows[i].buyerCode, cs),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: wNum,
                                child: Center(
                                  child: Text(
                                    format(rows[i].bVal),
                                    style: buyerNumStyle,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: wNum,
                                child: Center(
                                  child: Text(
                                    format(rows[i].bLot),
                                    style: buyerNumStyle,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: wNum,
                                child: Center(
                                  child: Text(
                                    formatPriceFull(rows[i].bAvg),
                                    style: buyerNumStyle,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              // --- DATA SELLER ---
                              SizedBox(
                                width: wCode,
                                child: Center(
                                  child: Text(
                                    rows[i].sellerCode,
                                    style: t.bodyMedium?.copyWith(
                                      color: _sellerColor(
                                        rows[i].sellerCode,
                                        cs,
                                      ),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: wNum,
                                child: Center(
                                  child: Text(
                                    format(rows[i].sVal),
                                    style: sellerStyle,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: wNum,
                                child: Center(
                                  child: Text(
                                    format(rows[i].sLot),
                                    style: sellerStyle,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: wNum,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    formatPriceFull(rows[i].sAvg),
                                    style: sellerStyle,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (i != rows.length - 1)
                          Divider(
                            height: 1,
                            color: cs.outline.withOpacity(.06),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
