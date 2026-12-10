import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/data/model/foreign_flow.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/utils/number_format.dart';
import 'package:cuan_app/utils/rupiah_compact.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Kartu Foreign Flow satu tanggal (desain 11).
///
/// [net] berasal dari seri, jadi tampil tanpa menunggu rincian. Beli, jual, persen, lot, frekuensi,
/// dan rata-rata harga berasal dari [day] dan menyusul; angka yang tidak ada ditulis "-", bukan nol.
class ForeignFlowCard extends StatelessWidget {
  const ForeignFlowCard({
    super.key,
    required this.date,
    required this.net,
    required this.day,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final DateTime date;
  final double net;
  final ForeignFlowDay? day;
  final bool loading;

  /// Kalimat dari friendlyError; null = rincian tidak gagal.
  final String? error;
  final VoidCallback onRetry;

  /// Lot dan frekuensi: pemisah ribuan, "+" di depan kalau positif.
  static String _signed(num? value) {
    if (value == null) return '-';
    final String text = NumberFormat('#,##0').format(value);
    return value > 0 ? '+$text' : text;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme t = theme.textTheme;
    final MarketColors market = MarketColors.of(context);
    final ForeignFlowDay? detail = day;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: .35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withValues(alpha: .15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            DateFormat('dd MMM yy').format(date),
            style: t.labelLarge?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          _Line(
            label: net >= 0 ? 'Net Foreign Buy' : 'Net Foreign Sell',
            value: formatRupiahCompact(net.abs(), decimals: 2),
            labelStyle: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            valueStyle: t.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: net >= 0 ? market.up : market.down,
            ),
          ),
          const SizedBox(height: 4),
          if (loading)
            const _DetailSkeleton()
          else if (error != null)
            _DetailError(message: error!, onRetry: onRetry)
          else if (detail != null && !detail.hasDetail)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Rincian beli dan jual belum tersedia untuk tanggal ini.',
                style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            )
          else if (detail != null)
            _Detail(day: detail),
        ],
      ),
    );
  }
}

/// Label di kiri, nilai di kanan. Label yang tidak muat turun baris; nilainya tidak pernah terpotong.
class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.labelStyle, this.valueStyle});

  final String label;
  final String value;
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: labelStyle ?? t.bodyMedium)),
          const SizedBox(width: 12),
          Text(value, style: valueStyle ?? t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.day});

  final ForeignFlowDay day;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme t = theme.textTheme;
    final MarketColors market = MarketColors.of(context);
    final double? foreignPct = day.foreignPct;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Line(label: 'Foreign Buy', value: formatRupiahCompact(day.foreignBuy, decimals: 2)),
        _Line(label: 'Foreign Sell', value: formatRupiahCompact(day.foreignSell, decimals: 2)),
        if (foreignPct != null) ...<Widget>[
          const SizedBox(height: 8),
          _PercentBar(foreignPct: foreignPct, foreign: market.foreign, domestic: market.local),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  'Asing ${foreignPct.toStringAsFixed(2)}%',
                  style: t.labelMedium?.copyWith(color: market.foreign, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Domestik ${(day.domesticPct ?? 100 - foreignPct).toStringAsFixed(2)}%',
                  textAlign: TextAlign.end,
                  style: t.labelMedium?.copyWith(color: market.local, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Divider(height: 1, color: cs.outline.withValues(alpha: .15)),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: _Stat(label: 'N. Lot', value: ForeignFlowCard._signed(day.netLot))),
            const SizedBox(width: 12),
            Expanded(child: _Stat(label: 'N. Freq', value: ForeignFlowCard._signed(day.netFreq))),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: _Stat(label: 'Avg Beli', value: formatPriceFull(day.avgBuy))),
            const SizedBox(width: 12),
            Expanded(child: _Stat(label: 'Avg Jual', value: formatPriceFull(day.avgSell))),
          ],
        ),
      ],
    );
  }
}

/// Batang Asing vs Domestik. Lebarnya sebanding dengan persen masing-masing.
class _PercentBar extends StatelessWidget {
  const _PercentBar({required this.foreignPct, required this.foreign, required this.domestic});

  final double foreignPct;
  final Color foreign;
  final Color domestic;

  @override
  Widget build(BuildContext context) {
    final int foreignFlex = (foreignPct * 100).round();
    final int domesticFlex = 10000 - foreignFlex;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(
          children: <Widget>[
            if (foreignFlex > 0)
              Expanded(flex: foreignFlex, child: ColoredBox(color: foreign, child: const SizedBox.expand())),
            if (domesticFlex > 0)
              Expanded(flex: domesticFlex, child: ColoredBox(color: domestic, child: const SizedBox.expand())),
          ],
        ),
      ),
    );
  }
}

/// Label kecil dan nilainya. Di layar sempit nilainya turun ke baris berikut, bukan terpotong.
class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextTheme t = theme.textTheme;
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text(label, style: t.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        Text(value, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextTheme t = theme.textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Rincian beli dan jual belum bisa dimuat.',
            style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(message, style: t.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 10),
          AppButton.secondary(
            label: 'Coba lagi',
            icon: Icons.refresh,
            expand: false,
            height: 48,
            fontSize: 14,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

/// Kerangka di tempat rincian selagi dimuat.
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat rincian',
    child: const Shimmer(
      child: Padding(
        padding: EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SkeletonBox(height: 16),
            SizedBox(height: 10),
            SkeletonBox(height: 16),
            SizedBox(height: 12),
            SkeletonBox(height: 8, radius: 4),
            SizedBox(height: 12),
            SkeletonBox(width: 180, height: 14),
            SizedBox(height: 8),
            SkeletonBox(width: 180, height: 14),
          ],
        ),
      ),
    ),
  );
}
