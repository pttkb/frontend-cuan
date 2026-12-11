import 'dart:math' as math;

import 'package:cuan_app/data/model/foreign_flow.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/utils/rupiah_compact.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Foreign-Domestic Activity satu tanggal: volume beli dan jual, asing di kiri dan domestik di kanan,
/// masing-masing satu batang bertumpuk (beli di atas, jual di bawah) dengan skala yang sama.
class ForeignDomesticCard extends StatelessWidget {
  const ForeignDomesticCard({super.key, required this.date, required this.volume});

  /// Tinggi kartu ini pada ukuran huruf biasa, untuk kerangkanya selagi dimuat.
  static const double usualHeight = 250;

  final DateTime date;
  final ForeignFlowVolume volume;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme t = theme.textTheme;
    final MarketColors market = MarketColors.of(context);
    final double foreignPct = volume.foreign / volume.total * 100;
    final double tallest = math.max(volume.foreign, volume.domestic);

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
            'Foreign-Domestic Activity',
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            'Volume (Shares) · ${DateFormat('dd MMM yy').format(date)}',
            style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: _Side(
                  initial: 'F',
                  buy: volume.foreignBuy,
                  sell: volume.foreignSell,
                  tallest: tallest,
                  color: market.foreign,
                  labelsFirst: true,
                ),
              ),
              const SizedBox(width: 32),
              Expanded(
                child: _Side(
                  initial: 'D',
                  buy: volume.domesticBuy,
                  sell: volume.domesticSell,
                  tallest: tallest,
                  color: market.local,
                  labelsFirst: false,
                ),
              ),
            ],
          ),
          Divider(height: 1, color: cs.outline.withValues(alpha: .4)),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(child: _Share(label: 'Foreign', pct: foreignPct, color: market.foreign)),
              const SizedBox(width: 32),
              Expanded(child: _Share(label: 'Domestic', pct: 100 - foreignPct, color: market.local)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Satu batang bertumpuk dan dua labelnya. [tallest] = jumlah volume batang yang paling tinggi.
class _Side extends StatelessWidget {
  const _Side({
    required this.initial,
    required this.buy,
    required this.sell,
    required this.tallest,
    required this.color,
    required this.labelsFirst,
  });

  static const double _fullHeight = 140;

  final String initial;
  final double buy;
  final double sell;
  final double tallest;
  final Color color;
  final bool labelsFirst;

  /// Volume sekecil apa pun tetap terlihat; yang nol tidak digambar.
  double _height(double value) => value <= 0 ? 0 : math.max(2, value / tallest * _fullHeight);

  @override
  Widget build(BuildContext context) {
    final MarketColors market = MarketColors.of(context);
    final List<Widget> parts = <Widget>[
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _label(context, 'Buy', buy, market.up),
            _label(context, 'Sell', sell, market.down),
          ],
        ),
      ),
      const SizedBox(width: 10),
      ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Beli lebih muda dari jual, seperti di Stockbit.
            _segment('Buy', buy, color.withValues(alpha: .5)),
            _segment('Sell', sell, color),
          ],
        ),
      ),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: labelsFirst ? parts : parts.reversed.toList(),
    );
  }

  Widget _segment(String side, double value, Color fill) => value <= 0
      ? const SizedBox(width: 44)
      : Container(
          key: ValueKey<String>('volume-$initial $side'),
          width: 44,
          height: _height(value),
          color: fill,
        );

  /// Label setinggi potongan batangnya, jadi sejajar; potongan yang pendek mengikuti tinggi label.
  Widget _label(BuildContext context, String side, double value, Color valueColor) {
    final TextTheme t = Theme.of(context).textTheme;
    final CrossAxisAlignment cross = labelsFirst ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: _height(value)),
      child: Align(
        alignment: labelsFirst ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              crossAxisAlignment: cross,
              children: <Widget>[
                Text(
                  '$initial $side',
                  style: t.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
                Text(
                  formatRupiahCompact(value, decimals: 2).replaceFirst('Rp ', ''),
                  style: t.bodyMedium?.copyWith(color: valueColor, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Porsi volume satu sisi: "Foreign  22.81%".
class _Share extends StatelessWidget {
  const _Share({required this.label, required this.pct, required this.color});

  final String label;
  final double pct;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 6,
      children: <Widget>[
        Text(label, style: t.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
        Text('${pct.toStringAsFixed(2)}%', style: t.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
      ],
    );
  }
}
