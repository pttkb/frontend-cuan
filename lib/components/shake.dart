import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Menggoyang [child] ke kiri-kanan sebentar setiap kali [trigger] berubah,
/// mis. kode OTP atau password salah. Tidak bergerak kalau animasi HP
/// dimatikan.
class Shake extends StatefulWidget {
  const Shake({
    super.key,
    required this.trigger,
    required this.child,
    this.distance = 8,
    this.duration = const Duration(milliseconds: 420),
  });

  /// Naikkan nilainya (mis. `_shake++`) untuk menggoyang.
  final int trigger;
  final Widget child;
  final double distance;
  final Duration duration;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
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
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value;
        // tiga ayunan yang makin kecil
        final dx = math.sin(t * math.pi * 6) * widget.distance * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}
