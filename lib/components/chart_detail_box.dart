import 'package:flutter/material.dart';

/// Satu baris di [ChartDetailBox]; [marker] = warna kotak penandanya dan [valueColor] = warna
/// nilainya, kalau ada.
typedef ChartDetailRow = ({String label, String value, Color? marker, Color? valueColor});

/// Kotak rincian yang muncul saat grafik ditahan atau diketuk.
class ChartDetailBox extends StatelessWidget {
  const ChartDetailBox({super.key, required this.title, required this.rows});

  final String title;
  final List<ChartDetailRow> rows;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: .95),
        border: Border.all(color: cs.outline.withValues(alpha: .3)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: <Widget>[
            Text(title, style: text.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
            for (final ChartDetailRow row in rows)
              Row(
                children: <Widget>[
                  if (row.marker case final Color color) ...<Widget>[
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(row.label, style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(width: 16),
                  const Spacer(),
                  Text(
                    row.value,
                    style: text.labelSmall?.copyWith(fontWeight: FontWeight.w600, color: row.valueColor),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
