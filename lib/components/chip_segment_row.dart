import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Baris chip selebar penuh (mis. timeframe chart 1m … 1M) dengan satu
/// sorotan yang meluncur ke chip terpilih. Sorotan digeser dengan transform
/// (bukan posisi/lebar), warna teks berganti halus.
class ChipSegmentRow extends StatelessWidget {
  const ChipSegmentRow({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.gap = 6,
    this.height = 32,
    this.background,
  });

  final List<String> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final double gap;
  final double height;

  /// Warna di belakang baris ini. Kosong: latar halaman.
  final Color? background;

  static const duration = Duration(milliseconds: 280);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    // Sama seperti chip lama: surfaceVariant (default = surface) 35%.
    final reduce = MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(8);
    final n = items.length;

    Widget cells(Widget Function(int i) cell) => Row(
      children: [
        for (var i = 0; i < n; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: cell(i)),
        ],
      ],
    );

    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = (c.maxWidth - gap * (n - 1)) / n;
          return Stack(
            children: [
              // 1) Latar chip biasa.
              cells(
                (i) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: .35),
                    borderRadius: radius,
                    border: Border.all(
                      color: cs.outline.withValues(alpha: .15),
                    ),
                  ),
                ),
              ),
              // 2) Sorotan: warna pekat (sudah dicampur dengan latarnya)
              //    supaya tampak sama seperti chip terpilih biasa.
              IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: selectedIndex.toDouble()),
                  duration: reduce ? Duration.zero : duration,
                  curve: Curves.easeOutCubic,
                  builder: (context, v, child) => Transform.translate(
                    offset: Offset(v * (w + gap), 0),
                    child: child,
                  ),
                  child: SizedBox(
                    width: w,
                    height: height,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          cs.primary.withValues(alpha: .12),
                          background ??
                              Theme.of(context).scaffoldBackgroundColor,
                        ),
                        borderRadius: radius,
                        border: Border.all(
                          color: cs.primary.withValues(alpha: .3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // 3) Label dan area sentuh.
              cells((i) {
                final on = i == selectedIndex;
                return Semantics(
                  button: true,
                  selected: on,
                  child: InkWell(
                    borderRadius: radius,
                    onTap: () {
                      if (i == selectedIndex) return;
                      HapticFeedback.selectionClick();
                      onSelected(i);
                    },
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: reduce ? Duration.zero : duration,
                        style: (t.labelMedium ?? const TextStyle()).copyWith(
                          color: on
                              ? cs.primary
                              : cs.onSurface.withValues(alpha: .75),
                          fontWeight: FontWeight.w700,
                        ),
                        child: Text(items[i]),
                      ),
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}
