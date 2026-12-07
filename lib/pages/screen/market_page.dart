import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/pages/screen/market_search_page.dart';
import 'package:cuan_app/providers/market_provider.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/utils/rupiah_compact.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/components/sliding_segments.dart';
import 'package:flutter/material.dart';
import 'package:cuan_app/pages/screen/stock_detail_page.dart';
import 'package:provider/provider.dart';

class MarketPage extends StatefulWidget {
  const MarketPage({super.key});

  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  int _segIndex =
      0; // 0=Gainers, 1=Losers, 2=Top Volume, 3=Net Foreign Buy, 4=Net Foreign Sell
  static const _segCount = 5;

  /// Arah pindah segmen terakhir: 1 = ke kanan, -1 = ke kiri (untuk animasi).
  int _dir = 1;

  /// Baris awal daftar muncul bertahap; dibuat ulang tiap ganti segmen.
  StaggerWindow _stagger = StaggerWindow();

  void _select(int i) {
    if (i == _segIndex || i < 0 || i >= _segCount) return;
    setState(() {
      _dir = i > _segIndex ? 1 : -1;
      _segIndex = i;
      _stagger = StaggerWindow();
    });
    // Daftar net asing dimuat saat pertama dibuka (sudah di-cache kalau Home memuatnya)
    final sp = context.read<StocksProvider>();
    if (i == 3) sp.fetchForeignBuy();
    if (i == 4) sp.fetchForeignSell();
    _syncWsSymbols(context.read<MarketProvider>());
  }

  // ===== Dummy data saham (samakan dengan HomePage agar konsisten) =====

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // context.read<MarketProvider>().loadAll(limit: 50);
      final p = context.read<MarketProvider>();
      await p.loadAll(limit: 50);
      // const wsBaseUrl = 'ws://10.0.2.2:8000';

      // // subscribe semua ticker yang tampil (gabung 3 list supaya update tetap jalan walau pindah tab)
      // final symbols = <String>{
      //   ...p.gainers.map((e) => e.ticker),
      //   ...p.losers.map((e) => e.ticker),
      //   ...p.volume.map((e) => e.ticker),
      // }.toList();

      // await p.startLivePrices(wsBaseUrl: wsBaseUrl, symbols: symbols);

      if (mounted) _syncWsSymbols(p);
    });
  }

  @override
  void dispose() {
    context.read<MarketProvider>().stopLivePrices();
    super.dispose();
  }

  void _syncWsSymbols(MarketProvider p) {
    // const wsBaseUrl = 'ws://10.0.2.2:8000';
    // final symbols = <String>{
    //   ...p.gainers.map((e) => e.ticker),
    //   ...p.losers.map((e) => e.ticker),
    //   ...p.volume.map((e) => e.ticker),
    // }.toList();
    // p.startLivePrices(wsBaseUrl: wsBaseUrl, symbols: symbols);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: false,
        title: Text(
          'List Saham',
          style: t.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: cs.onSurface,
          ),
        ),
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: Icon(Icons.arrow_back, color: cs.onSurface),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        actions: [
          IconButton(
            icon: Icon(Icons.search, color: cs.onSurface),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MarketSearchPage()),
              );
            },
          ),
          const SizedBox(width: 8), // Jarak margin kanan
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(12),
          child: Divider(
            height: 1,
            thickness: 1,
            color: cs.outline.withValues(alpha: .12),
          ),
        ),
      ),

      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 8),

            // ===== Segmented top (sesuai prototype) =====
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SlidingSegments(
                labels: const [
                  'Top Gainers',
                  'Top Losers',
                  'Top Volume',
                  'Net Foreign Buy',
                  'Net Foreign Sell',
                ],
                index: _segIndex,
                onChanged: _select,
              ),
            ),

            const SizedBox(height: 8),

            // ===== Header kolom =====
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Nama',
                      style: t.textTheme.labelMedium?.copyWith(
                        color: cs.onSurface.withValues(alpha: .6),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: _calcPriceWidth(context),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Text(
                          _segIndex >= 3 ? 'Net Asing' : 'Harga',
                          key: ValueKey(_segIndex >= 3),
                          style: t.textTheme.labelMedium?.copyWith(
                            color: cs.onSurface.withValues(alpha: .6),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: cs.outline.withValues(alpha: .12)),

            // ===== List saham =====
            Expanded(
              // Geser kiri/kanan di daftar = pindah ke segmen sebelah.
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v.abs() < 350) return;
                  _select(_segIndex + (v < 0 ? 1 : -1));
                },
                // child: Consumer<MarketProvider>(
                child: Consumer<StocksProvider>(
                  builder: (_, p, __) => DirectionalSwitcher(
                    dir: _dir,
                    child: () {
                      List<StockListItem> current() {
                        // if (_segIndex == 0) return p.gainers;
                        // if (_segIndex == 1) return p.losers;
                        // return p.volume;
                        if (_segIndex == 0) return p.topGainers ?? [];
                        if (_segIndex == 1) return p.topLosers ?? [];
                        if (_segIndex == 2) return p.topVolume ?? [];
                        if (_segIndex == 3) return p.topForeignBuy ?? [];
                        return p.topForeignSell ?? [];
                      }

                      // Cek loading status dari masing-masing list
                      bool isLoading = switch (_segIndex) {
                        0 => p.loadingGainers,
                        1 => p.loadingLosers,
                        2 => p.loadingVolume,
                        3 => p.loadingForeignBuy,
                        _ => p.loadingForeignSell,
                      };

                      if (isLoading && current().isEmpty) {
                        return SkeletonList(
                          key: ValueKey('loading-$_segIndex'),
                          label: 'Memuat daftar saham',
                          item: const StockRowSkeleton(),
                        );
                      }
                      _stagger.mark(hasData: current().isNotEmpty);
                      final stagger = _stagger;
                      // if (p.loading && current().isEmpty) {
                      //   return const Center(child: CircularProgressIndicator());
                      // }
                      // if (p.error != null && current().isEmpty) {
                      //   return Center(
                      //     child: Column(
                      //       mainAxisSize: MainAxisSize.min,
                      //       children: [
                      //         Text(
                      //           p.error!,
                      //           style: TextStyle(
                      //             color: Theme.of(context).colorScheme.error,
                      //           ),
                      //         ),
                      //         const SizedBox(height: 8),
                      //         OutlinedButton(
                      //           onPressed: () => context
                      //               .read<MarketProvider>()
                      //               .loadAll(limit: 50),
                      //           child: const Text('Coba lagi'),
                      //         ),
                      //       ],
                      //     ),
                      //   );
                      // }

                      return CuanRefresh(
                        key: ValueKey('list-$_segIndex'),
                        // onRefresh: () => context.read<MarketProvider>().refreshOne(
                        //   _segIndex == 0
                        //       ? 'gainers'
                        //       : _segIndex == 1
                        //       ? 'losers'
                        //       : 'volume',
                        //   limit: 50,
                        // ),
                        // Daftar yang tampil berasal dari StocksProvider, jadi itu yang dimuat ulang
                        // (dulu memanggil MarketProvider.refreshOne yang tidak memengaruhi tampilan).
                        onRefresh: () {
                          final sp = context.read<StocksProvider>();
                          return switch (_segIndex) {
                            0 => sp.fetchGainers(force: true),
                            1 => sp.fetchLosers(force: true),
                            2 => sp.fetchVolume(force: true),
                            3 => sp.fetchForeignBuy(force: true),
                            _ => sp.fetchForeignSell(force: true),
                          };
                        },
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount:
                              current().length +
                              (p.topAsOfLabel == null ? 0 : 1),
                          separatorBuilder: (_, i) {
                            final row = i - (p.topAsOfLabel == null ? 0 : 1);
                            return StaggerIn(
                              index: row < 0 ? 0 : row,
                              animate: row >= 0 && stagger.shouldAnimate(row),
                              child: Divider(
                                height: 1,
                                color: Theme.of(
                                  context,
                                ).colorScheme.outline.withValues(alpha: .06),
                              ),
                            );
                          },
                          itemBuilder: (context, i) {
                            if (p.topAsOfLabel != null) {
                              if (i == 0) {
                                return Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    8,
                                    16,
                                    4,
                                  ),
                                  child: Text(
                                    p.topAsOfLabel!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface
                                              .withValues(alpha: .6),
                                        ),
                                  ),
                                );
                              }
                              i -= 1;
                            }
                            final s = current()[i];
                            final up = (s.changePoint ?? 0) >= 0;
                            final color = up
                                ? const Color(0xFF21C07A)
                                : Colors.red.shade600;

                            final rowIndex = i;
                            return StaggerIn(
                              index: rowIndex,
                              animate: stagger.shouldAnimate(rowIndex),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 6,
                                ),
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: Theme.of(
                                    context,
                                  ).colorScheme.surfaceVariant,
                                  backgroundImage:
                                      (s.logoUrl != null &&
                                          s.logoUrl!.isNotEmpty)
                                      ? NetworkImage(s.logoUrl!)
                                      : null,
                                  child:
                                      (s.logoUrl == null || s.logoUrl!.isEmpty)
                                      ? Text(
                                          s.ticker.substring(0, 1),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        )
                                      : null,
                                ),
                                title: Row(
                                  children: [
                                    Text(
                                      s.ticker,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurface,
                                          ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        s.companyName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                                  .withValues(alpha: .7),
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: SizedBox(
                                  width: _calcPriceWidth(context),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (_segIndex >= 3)
                                        Text(
                                          formatRupiahCompact(
                                            s.netForeignIdr,
                                            withSign: true,
                                          ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                color:
                                                    (s.netForeignIdr ?? 0) >= 0
                                                    ? const Color(0xFF21C07A)
                                                    : Colors.red.shade600,
                                              ),
                                        ),
                                      Text(
                                        s.lastPrice?.toStringAsFixed(0) ?? '-',
                                        style: _segIndex >= 3
                                            ? Theme.of(
                                                context,
                                              ).textTheme.labelSmall?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface
                                                    .withValues(alpha: .7),
                                              )
                                            : Theme.of(
                                                context,
                                              ).textTheme.titleSmall?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              up
                                                  ? Icons.arrow_drop_up
                                                  : Icons.arrow_drop_down,
                                              color: color,
                                              size: 20,
                                            ),
                                            Text(
                                              _fmtDelta(
                                                s.changePoint,
                                                s.changePct,
                                              ),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: color,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => StockDetailPage(
                                        ticker: s.ticker,
                                        company: s.companyName,
                                        price: (s.lastPrice ?? 0).toInt(),
                                        change: (s.changePoint ?? 0).toInt(),
                                        changePct: s.changePct ?? 0,
                                        logoUrl: s.logoUrl,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      );
                    }(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _fmtDelta(double? pt, double? pct) {
  final p0 = pt == null
      ? '-'
      : (pt >= 0 ? '+${pt.toStringAsFixed(0)}' : pt.toStringAsFixed(0));
  final p1 = pct == null
      ? '-'
      : '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%';
  return '$p0  ($p1)';
}
/* ===================== Widgets & utils ===================== */

double _calcPriceWidth(BuildContext context) {
  final w = MediaQuery.of(context).size.width;
  if (w <= 340) return 86;
  if (w <= 380) return 96;
  return 110;
}
