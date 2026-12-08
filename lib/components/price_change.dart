import 'package:cuan_app/styles/market_colors.dart';
import 'package:flutter/material.dart';

/// Perubahan harga: panah + "+25  (+0,41%)" berwarna naik/turun.
/// Perubahan 0 tampil netral tanpa panah dan tanpa tanda ("0  (0.00%)");
/// dulu tampil hijau "+0".
///
/// [change] dan [pct] boleh null (tampil "-").
class PriceChange extends StatelessWidget {
  const PriceChange({
    super.key,
    required this.change,
    required this.pct,
    this.style,
    this.iconSize = 20,
    this.changeDecimals = 0,
    this.showArrow = true,
  });

  final double? change;
  final double? pct;
  final TextStyle? style;
  final double iconSize;
  final int changeDecimals;
  final bool showArrow;

  /// Teks tanpa warna, mis. untuk Semantics atau tes.
  static String format(double? change, double? pct, {int changeDecimals = 0}) {
    String signed(double v, int d) {
      final s = v.abs().toStringAsFixed(d);
      if (double.parse(s) == 0) return s; // "0", bukan "+0" / "-0"
      return '${v > 0 ? '+' : '-'}$s';
    }

    final a = change == null ? '-' : signed(change, changeDecimals);
    final b = pct == null ? '-' : '${signed(pct, 2)}%';
    return '$a  ($b)';
  }

  @override
  Widget build(BuildContext context) {
    final colors = MarketColors.of(context);
    // Arah dari perubahan harga; kalau kosong, dari persen.
    final dir = _rounded(change, changeDecimals) ?? _rounded(pct, 2);
    final color = colors.forChange(dir);
    final arrow = MarketColors.arrowFor(dir);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showArrow && arrow != null)
          Icon(arrow, color: color, size: iconSize),
        Text(
          format(change, pct, changeDecimals: changeDecimals),
          style: (style ?? Theme.of(context).textTheme.labelSmall)?.copyWith(
            color: color,
          ),
        ),
      ],
    );
  }

  /// Nilai setelah dibulatkan seperti yang tampil (−0,004 → 0 → datar).
  static double? _rounded(double? v, int decimals) =>
      v == null ? null : double.parse(v.toStringAsFixed(decimals));
}
