import 'package:flutter/material.dart';

/// Daftar berganti searah perpindahan segmen: [dir] 1 = daftar baru masuk
/// dari kanan (yang lama keluar ke kiri), -1 sebaliknya. Ganti isi dengan
/// key yang sama (mis. data dimuat ulang) tidak memicu animasi.
class DirectionalSwitcher extends StatelessWidget {
  const DirectionalSwitcher({
    super.key,
    required this.dir,
    required this.child,
  });

  final int dir;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      transitionBuilder: (c, anim) {
        final incoming = c.key == child.key;
        final dx = .18 * dir;
        final offset = Tween(
          begin: Offset(incoming ? dx : -dx, 0),
          end: Offset.zero,
        ).animate(anim);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(position: offset, child: c),
        );
      },
      child: child,
    );
  }
}

/// Segmen pilihan dengan satu sorotan yang bergeser (dan menyesuaikan lebar)
/// ke segmen terpilih; segmen terpilih digulir ke tengah kalau tidak muat.
class SlidingSegments extends StatefulWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const SlidingSegments({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  @override
  State<SlidingSegments> createState() => _SlidingSegmentsState();
}

class _SlidingSegmentsState extends State<SlidingSegments> {
  final _rowKey = GlobalKey();
  late List<GlobalKey> _keys = _makeKeys();
  List<Rect>? _rects; // posisi tiap segmen relatif ke Row

  List<GlobalKey> _makeKeys() => [for (final _ in widget.labels) GlobalKey()];

  static const _duration = Duration(milliseconds: 320);

  @override
  void didUpdateWidget(SlidingSegments old) {
    super.didUpdateWidget(old);
    if (old.labels.length != widget.labels.length) {
      _keys = _makeKeys();
      _rects = null;
    }
    if (old.index != widget.index) _scrollToSelected(animate: true);
  }

  void _scrollToSelected({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[widget.index].currentContext;
      if (ctx == null || !mounted) return;
      final reduce = MediaQuery.disableAnimationsOf(context);
      Scrollable.ensureVisible(
        ctx,
        alignment: .5,
        duration: animate && !reduce ? _duration : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// Ukur posisi segmen setelah layout; ulang kalau berubah (mis. ukuran huruf).
  void _measure() {
    final row = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    if (row == null || !row.hasSize) return;
    final rects = <Rect>[];
    for (final k in _keys) {
      final box = k.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final o = box.localToGlobal(Offset.zero, ancestor: row);
      rects.add(o & box.size);
    }
    final old = _rects;
    final same =
        old != null &&
        old.length == rects.length &&
        Iterable.generate(rects.length).every((i) => old[i] == rects[i]);
    if (!same && mounted) setState(() => _rects = rects);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

    Widget item(String text, int i) {
      final on = i == widget.index;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            key: _keys[i],
            borderRadius: BorderRadius.circular(20),
            onTap: () => widget.onChanged(i),
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cs.surfaceVariant.withValues(alpha: .25),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cs.outline.withValues(alpha: .20)),
              ),
              child: AnimatedDefaultTextStyle(
                duration: reduce ? Duration.zero : _duration,
                style: (t.labelLarge ?? const TextStyle()).copyWith(
                  fontWeight: FontWeight.w700,
                  color: on ? cs.primary : cs.onSurface.withValues(alpha: .75),
                ),
                child: Text(text),
              ),
            ),
          ),
        ),
      );
    }

    final rect = (_rects != null && widget.index < _rects!.length)
        ? _rects![widget.index]
        : null;

    // Lima segmen tidak muat sebaris di HP kecil, jadi bisa digeser ke samping.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Stack(
        children: [
          Row(
            key: _rowKey,
            children: [
              for (var i = 0; i < widget.labels.length; i++)
                item(widget.labels[i], i),
            ],
          ),
          // Sorotan yang bergeser, di atas latar segmen (tidak menghalangi tap).
          if (rect != null)
            AnimatedPositioned(
              duration: reduce ? Duration.zero : _duration,
              curve: Curves.easeOutCubic,
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: .35),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
