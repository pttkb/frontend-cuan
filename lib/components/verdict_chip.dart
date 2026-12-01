import 'package:flutter/material.dart';

/// Label penilaian AI atas sebuah berita: berpengaruh, bias, atau data kurang.
class VerdictChip extends StatelessWidget {
  const VerdictChip(
    this.verdict, {
    super.key,
    this.unknownLabel = 'TIDAK DINILAI',
  });

  /// `berpengaruh`, `bias`, `tidak_cukup_data`, atau null.
  final String? verdict;

  /// Teks untuk berita tanpa penilaian.
  final String unknownLabel;

  static const _styles = {
    'berpengaruh': ('BERPENGARUH', Colors.green),
    'bias': ('BIAS', Colors.orange),
    'tidak_cukup_data': ('DATA KURANG', Colors.blueGrey),
  };

  @override
  Widget build(BuildContext context) {
    final (label, color) = _styles[verdict] ?? (unknownLabel, Colors.grey);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
