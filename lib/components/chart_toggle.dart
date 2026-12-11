import 'package:flutter/material.dart';

/// Pilihan bentuk grafik berupa deretan ikon, satu yang aktif.
class ChartToggle extends StatelessWidget {
  const ChartToggle({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<({IconData icon, String tooltip})> options;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return SegmentedButton<int>(
      segments: <ButtonSegment<int>>[
        for (final (int i, ({IconData icon, String tooltip}) option) in options.indexed)
          ButtonSegment<int>(value: i, icon: Icon(option.icon, size: 20), tooltip: option.tooltip),
      ],
      selected: <int>{selected},
      onSelectionChanged: (Set<int> value) => onChanged(value.single),
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        foregroundColor: cs.onSurfaceVariant,
        selectedForegroundColor: cs.primary,
        selectedBackgroundColor: cs.primary.withValues(alpha: .12),
        side: BorderSide(color: cs.outline.withValues(alpha: .3)),
      ),
    );
  }
}
