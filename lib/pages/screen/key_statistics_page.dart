import 'package:cuan_app/utils/number_format.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/providers/stock_detail_provider.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/tab_page_route.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

class KeyStatisticsPage extends StatefulWidget {
  const KeyStatisticsPage({super.key, required this.ticker});
  final String ticker;

  /// Tag hero strip tab (Ringkasan / Key Statistics / Informasi Broker) yang
  /// sama di halaman detail saham dan halaman ini.
  static String tabsHeroTag(String ticker) =>
      'stock-tabs:${ticker.toUpperCase()}';

  @override
  State<KeyStatisticsPage> createState() => _KeyStatisticsPageState();
}

class _KeyStatisticsPageState extends State<KeyStatisticsPage> {
  // ---------- kecil-kecil helper ----------
  String _n(num? v, {int decimals = 0}) {
    if (v == null) return '-';

    // Gunakan formatter currency dengan symbol kosong.
    // Ini secara paksa dan ketat akan menampilkan angka di belakang koma
    // sesuai jumlah 'decimals' yang kita minta!
    return NumberFormat.currency(
      symbol: '',
      decimalDigits: decimals,
    ).format(v).trim();
  }

  // Khusus EPS: dipotong, tidak dibulatkan (permintaan tim, samakan dengan Stockbit)
  String _eps(num? v) =>
      v == null ? '-' : _n(truncateDecimals(v, 2), decimals: 2);

  String _p(num? v) => v == null ? '-' : '${v.toStringAsFixed(2)}%';

  // Helper untuk menghitung nilai Standalone (Q saat ini dikurangi Q sebelumnya)
  num? _calcStandalone(dynamic current, dynamic prev) {
    if (current == null) return null;
    if (prev == null)
      return current
          as num; // Kalau Q sebelumnya bolong, tampilkan angka aslinya saja
    return (current as num) - (prev as num);
  }

  String _d(dynamic v) {
    if (v == null) return '-';
    DateTime? dt;
    if (v is DateTime) {
      dt = v;
    } else if (v is String) {
      dt = DateTime.tryParse(v); // works for 'YYYY-MM-DD' / ISO8601
    }
    if (dt == null) return v.toString(); // fallback tampilkan apa adanya
    return DateFormat('dd MMM yyyy').format(dt);
  }

  TableRow _head(BuildContext context, List<String> cells) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return TableRow(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(.5),
      ),
      children: [
        for (int i = 0; i < cells.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Align(
              alignment: i == 0 ? Alignment.centerLeft : Alignment.center,
              child: Text(
                cells[i],
                textAlign: i == 0 ? TextAlign.left : TextAlign.center,
                style: t.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface.withOpacity(.85),
                ),
              ),
            ),
          ),
      ],
    );
  }

  TableRow _row(
    BuildContext context,
    List<String> cells, {
    bool isBold = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return TableRow(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.outline.withOpacity(.08))),
      ),
      children: [
        for (int i = 0; i < cells.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Align(
              alignment: i == 0 ? Alignment.centerLeft : Alignment.center,
              child: Text(
                cells[i],
                textAlign: i == 0 ? TextAlign.left : TextAlign.center,
                style: t.bodyMedium?.copyWith(
                  color: cs.onSurface.withOpacity(.85),
                  fontWeight: isBold ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String s) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Text(
        s,
        style: t.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: cs.onSurface,
        ),
      ),
    );
  }

  Widget _kvBox(BuildContext context, List<List<String>> kv) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outline.withOpacity(0.1)),
      ),
      child: Column(
        children: kv.asMap().entries.map((entry) {
          final isLast = entry.key == kv.length - 1;
          final e = entry.value;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              border: isLast
                  ? null
                  : Border(
                      bottom: BorderSide(color: cs.outline.withOpacity(.08)),
                    ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    e.first,
                    style: t.bodyMedium?.copyWith(
                      color: cs.onSurface.withOpacity(0.8),
                    ),
                  ),
                ),
                Text(
                  e.last,
                  style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  double? _safeChangePct(double? last, double? prev) {
    if (last == null || prev == null || prev == 0) return null;
    return (last - prev) / prev * 100.0;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Tanpa candle: jangan timpa chart halaman detail (mis. 1D) dengan 1m.
      context.read<StockDetailProvider>().loadAll(
        widget.ticker,
        withCandles: false,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = context.watch<StockDetailProvider>();

    final latest = p.latest; // Per, Pbv, Roe, Der, eps_ttm
    final divs = p.dividends; // List<DividendItem>
    // final ratios = p.ratios; // List<RatioItem> (Bisa dipake nanti buat tabel EPS/Ratios)

    return DefaultTabController(
      length: 3,
      initialIndex: 1, // Key Statistics aktif
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const BackButtonIcon(),
            onPressed: () =>
                Navigator.pop(context, 0), // Kembalikan nilai 0 (Tab Ringkasan)
          ),
          title: Text(widget.ticker.isEmpty ? 'Key Statistics' : widget.ticker),
          centerTitle: false,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(44),
            child: Container(
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: cs.outline.withOpacity(.15)),
                ),
              ),
              child: TabStripHero(
                tag: KeyStatisticsPage.tabsHeroTag(widget.ticker),
                tabBar: TabBar(
                  onTap: (i) {
                    if (i == 0) Navigator.pop(context, 0); // Ringkasan
                    if (i == 2) {
                      final d = p.detail;
                      final last = p.liveLast ?? d?.lastPrice;
                      final prev = d?.prevClose;
                      final chg =
                          p.liveChangePoint ?? ((last ?? 0) - (prev ?? 0));
                      final pct = p.liveChangePct ?? _safeChangePct(last, prev);

                      Navigator.pushNamed(
                        context,
                        AppRoutes.brokerInfo,
                        arguments: {
                          'ticker': widget.ticker,
                          'companyName': d?.companyName ?? '',
                          'logoUrl':
                              d?.logoUrl ??
                              '', // 👈 cek nama field asli di StockDetail model kamu
                          'price': last,
                          'change': chg,
                          'changePct': pct,
                        },
                      );
                    }
                  },
                  indicatorColor: cs.primary,
                  indicatorWeight: 2,
                  labelColor: cs.onSurface,
                  unselectedLabelColor: cs.onSurface.withOpacity(.6),
                  tabs: const [
                    Tab(text: 'Ringkasan'),
                    Tab(text: 'Key Statistics'),
                    Tab(text: 'Informasi Broker'),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Skeleton → isi memudar silang, bukan langsung berganti.
        body: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          child: p.loading && latest == null
              ? const _KeyStatsSkeleton(key: ValueKey('ks-skeleton'))
              : CuanRefresh(
                  key: const ValueKey('ks-content'),
                  onRefresh: () => p.loadAll(widget.ticker, withCandles: false),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      24 + MediaQuery.of(context).padding.bottom,
                    ),
                    children: [
                      // ===== EARNINGS PER SHARE (Tabel Kompleks) =====
                      _sectionTitle(context, 'Earnings Per Share'),
                      Card(
                        elevation: 0,
                        margin: EdgeInsets.zero,
                        color: cs.surfaceContainerLowest,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: cs.outline.withOpacity(0.1)),
                        ),
                        child: Builder(
                          builder: (context) {
                            // Pastikan data matrix ada (biasanya 4 tahun)
                            // final m = p.earningsMatrix;
                            // if (m.isEmpty) {
                            //   return const Padding(
                            //     padding: EdgeInsets.all(16.0),
                            //     child: Center(child: Text("Data belum tersedia")),
                            //   );
                            // }
                            final rawMatrix = p.earningsMatrix;
                            if (rawMatrix.isEmpty) {
                              return const Padding(
                                padding: EdgeInsets.all(16.0),
                                child: Center(
                                  child: Text("Data belum tersedia"),
                                ),
                              );
                            }

                            // FIX: Dibalik (reversed) agar tahun terbaru ada di kiri!
                            final m = rawMatrix.reversed.toList();

                            // Ambil daftar tahun dari data (contoh: 2022, 2023, 2024, 2025)
                            final years = m
                                .map((e) => e['year'].toString())
                                .toList();

                            // Bikin lebar kolom dinamis:
                            // Kolom pertama (Period) lebarnya 90, sisanya (Tahun) lebarnya 75
                            Map<int, TableColumnWidth> colWidths = {
                              0: const FixedColumnWidth(90),
                            };
                            for (int i = 0; i < years.length; i++) {
                              colWidths[i + 1] = const FixedColumnWidth(75);
                            }

                            // Bungkus dengan ScrollView Horizontal
                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              child: Table(
                                defaultVerticalAlignment:
                                    TableCellVerticalAlignment.middle,
                                columnWidths: colWidths,
                                children: [
                                  _head(context, [
                                    'Period',
                                    ...years.map((y) => '$y\n(Rp)'),
                                  ]),
                                  _row(context, [
                                    'Q1 (Mar)',
                                    ...m.map((e) => _eps(e['q1'])),
                                  ]),
                                  _row(context, [
                                    'Q2 (Jun)',
                                    ...m.map(
                                      (e) => _eps(
                                        _calcStandalone(e['q2'], e['q1']),
                                      ),
                                    ),
                                  ]),
                                  _row(context, [
                                    'Q3 (Sep)',
                                    ...m.map(
                                      (e) => _eps(
                                        _calcStandalone(e['q3'], e['q2']),
                                      ),
                                    ),
                                  ]),
                                  _row(context, [
                                    'Q4 (Dec)',
                                    // Jika e['q4'] null, otomatis pakai e['fy']. Jika masih null, pakai e['full_year']
                                    ...m.map(
                                      (e) => _eps(
                                        _calcStandalone(
                                          e['q4'] ?? e['eps'] ?? e['fy'],
                                          e['q3'],
                                        ),
                                      ),
                                    ),
                                  ]),
                                  _row(context, [
                                    'EPS (Annual)',
                                    ...m.map((e) => _eps(e['eps'])),
                                  ], isBold: true),
                                  _row(context, [
                                    'DPS',
                                    ...m.map((e) => _n(e['dps'])),
                                  ], isBold: true),
                                  _row(context, [
                                    'DPR',
                                    ...m.map((e) => _p(e['dpr'])),
                                  ], isBold: true),
                                ],
                              ),
                            );
                          },
                        ),
                      ),

                      // ===== DIVIDEND =====
                      _sectionTitle(context, 'Dividend'),
                      Card(
                        elevation: 0,
                        margin: EdgeInsets.zero,
                        color: cs.surfaceContainerLowest,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: cs.outline.withOpacity(0.1)),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Table(
                            columnWidths: const {
                              0: FlexColumnWidth(1),
                              1: FlexColumnWidth(1),
                              2: FlexColumnWidth(1.2),
                              3: FlexColumnWidth(1.2),
                            },
                            children: [
                              _head(context, [
                                'Year',
                                'IDR',
                                'Ex Date',
                                'Pay Date',
                              ]),
                              if (divs.isEmpty)
                                _row(context, ['-', '-', '-', '-'])
                              else
                                for (final d in divs.take(6))
                                  _row(context, [
                                    d.year?.toString() ?? '-',
                                    _n(d.amountIdr, decimals: 0),
                                    _d(d.exDate),
                                    _d(d.payDate),
                                  ]),
                            ],
                          ),
                        ),
                      ),

                      // ===== MOST RECENT QUARTER =====
                      _sectionTitle(
                        context,
                        // dari backend (periode neraca terbaru); dulu ditulis mati "31 May 2025"
                        'Most Recent Quarter : ${latest?.mostRecentQuarter ?? '-'}',
                      ),
                      // Label periode: [Q] kuartal terbaru, [FY] tahunan terakhir,
                      // [TTM] 12 bulan terakhir (sesuai spesifikasi tim)
                      _kvBox(context, [
                        ['Financial Year End', latest?.financialYearEnd ?? '-'],
                        ['TTM Period', latest?.ttmPeriod ?? '-'],
                        ['Fiscal Year (FY)', latest?.fyPeriod ?? '-'],
                        ['Issued Shares [Q]', _n(latest?.issuedShares)],
                      ]),

                      // ===== FUNDAMENTAL =====
                      _sectionTitle(context, 'Fundamental'),
                      _kvBox(context, [
                        ['Assets [Q]', _n(latest?.assets)],
                        ['Liability [Q]', _n(latest?.liability)],
                        ['Equity [Q]', _n(latest?.equity)],
                        ['Sales [TTM]', _n(latest?.sales)],
                        [
                          'Operating Cash Flow [TTM]',
                          _n(latest?.operatingCashFlow),
                        ],
                        ['Net Cash Flow [TTM]', _n(latest?.netCashFlow)],
                        ['Cap.Ex [TTM]', _n(latest?.capEx)],
                        ['Op.Exp [TTM]', _n(latest?.opExp)],
                        ['Operating Profit [TTM]', _n(latest?.operatingProfit)],
                        ['Net Profit [TTM]', _n(latest?.netProfit)],
                      ]),

                      // ===== EARNINGS =====
                      _sectionTitle(context, 'Earnings'),
                      _kvBox(context, [
                        ['Dividend Per Share (DPS) [TTM]', _n(latest?.dps)],
                        ['Earning Per Share (EPS) [TTM]', _eps(latest?.epsTtm)],
                        [
                          'Revenue Per Share (RPS) [TTM]',
                          _n(latest?.rps, decimals: 2),
                        ],
                        [
                          'Book Value Per Share (BVPS) [Q]',
                          _n(latest?.bvps, decimals: 2),
                        ],
                      ]),

                      // ===== VALUATION =====
                      _sectionTitle(context, 'Valuation'),
                      _kvBox(context, [
                        ['Dividend Yield [TTM]', _p(latest?.dividendYield)],
                        // PER, PSR, PCFR tampil 2 baris: [TTM] & [FY] (permintaan tim)
                        [
                          'Price Earning Ratio (PER) [TTM]',
                          _n(latest?.per, decimals: 2),
                        ],
                        [
                          'Price Earning Ratio (PER) [FY]',
                          _n(latest?.perFy, decimals: 2),
                        ],
                        [
                          'Price Sales Ratio (PSR) [TTM]',
                          _n(latest?.psr, decimals: 2),
                        ],
                        [
                          'Price Sales Ratio (PSR) [FY]',
                          _n(latest?.psrFy, decimals: 2),
                        ],
                        [
                          'Price Cash Flow Ratio (PCFR) [TTM]',
                          _n(latest?.pcfr, decimals: 2),
                        ],
                        [
                          'Price Cash Flow Ratio (PCFR) [FY]',
                          _n(latest?.pcfrFy, decimals: 2),
                        ],
                        [
                          'Price Book Value Ratio (PBVR) [Q]',
                          _n(latest?.pbv, decimals: 2),
                        ],
                      ]),

                      // ===== PROFITABILITY =====
                      _sectionTitle(context, 'Profitability'),
                      _kvBox(context, [
                        ['Dividend Payout Ratio (DPR) [FY]', _p(latest?.dpr)],
                        ['Gross Profit Margin (GPM) [TTM]', _p(latest?.gpm)],
                        [
                          'Operating Profit Margin (OPM) [TTM]',
                          _p(latest?.opm),
                        ],
                        ['Net Profit Margin (NPM) [TTM]', _p(latest?.npm)],
                        ['EBITM [TTM]', _p(latest?.ebitm)],
                        ['Return On Equity (ROE) [TTM]', _p(latest?.roe)],
                        ['Return On Assets (ROA) [TTM]', _p(latest?.roa)],
                      ]),

                      // ===== LIQUIDITY =====
                      _sectionTitle(context, 'Liquidity'),
                      _kvBox(context, [
                        [
                          'Debt Equity Ratio (DER) [Q]',
                          _n(latest?.der, decimals: 2),
                        ],
                        ['Cash Ratio (CR) [Q]', _p(latest?.cashRatio)],
                        ['Quick Ratio (QR) [Q]', _p(latest?.quickRatio)],
                        ['Current Ratio (CRR) [Q]', _p(latest?.currentRatio)],
                      ]),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Placeholder Key Statistics: judul seksi dan baris tabel.
class _KeyStatsSkeleton extends StatelessWidget {
  const _KeyStatsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat Key Statistics',
    child: Shimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        children: [
          for (var section = 0; section < 2; section++) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: SkeletonBox(width: 180, height: 18),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < 6; i++) const KeyValueSkeleton(),
            const SizedBox(height: 24),
          ],
        ],
      ),
    ),
  );
}
