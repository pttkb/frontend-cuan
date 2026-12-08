import 'package:flutter/material.dart';

/// Ikon bintang watchlist. Saat berubah jadi aktif (ditambahkan ke
/// watchlist), bintang "pop" (mengecil lalu memantul lebih besar) dan
/// sebuah cincin emas memancar lalu memudar. Hanya scale dan opacity.
class WatchStar extends StatefulWidget {
  const WatchStar({
    super.key,
    required this.active,
    required this.inactiveColor,
    this.activeColor = const Color(0xFFFFC107),
    this.size = 24,
  });

  final bool active;
  final Color activeColor;
  final Color inactiveColor;
  final double size;

  static const duration = Duration(milliseconds: 650);

  @override
  State<WatchStar> createState() => _WatchStarState();
}

class _WatchStarState extends State<WatchStar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: WatchStar.duration,
    value: 1, // 1 = diam
  );

  late final Animation<double> _iconScale = _c.drive(
    TweenSequence([
      TweenSequenceItem(
        tween: Tween(
          begin: .55,
          end: 1.3,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.3,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.elasticOut)),
        weight: 65,
      ),
    ]),
  );
  late final Animation<double> _ringScale = _c.drive(
    Tween(begin: .5, end: 1.7).chain(CurveTween(curve: Curves.easeOutCubic)),
  );
  late final Animation<double> _ringOpacity = _c.drive(
    Tween(begin: .9, end: 0.0).chain(CurveTween(curve: Curves.easeOut)),
  );

  @override
  void didUpdateWidget(WatchStar old) {
    super.didUpdateWidget(old);
    if (!old.active &&
        widget.active &&
        !MediaQuery.disableAnimationsOf(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          IgnorePointer(
            child: FadeTransition(
              opacity: _ringOpacity,
              child: ScaleTransition(
                scale: _ringScale,
                child: SizedBox(
                  width: s * 1.3,
                  height: s * 1.3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: widget.activeColor, width: 2),
                    ),
                  ),
                ),
              ),
            ),
          ),
          ScaleTransition(
            scale: _iconScale,
            child: Icon(
              widget.active ? Icons.star : Icons.star_border,
              size: s,
              color: widget.active ? widget.activeColor : widget.inactiveColor,
            ),
          ),
        ],
      ),
    );
  }
}
