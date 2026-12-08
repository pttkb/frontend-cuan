import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Lencana centang untuk layar "Pembayaran Berhasil": lingkaran membesar
/// dengan sedikit memantul, centang tergambar dari kiri ke kanan, lalu
/// cincin tipis memancar keluar dan memudar. Sekali jalan (±900 ms).
///
/// Kalau animasi HP dimatikan, langsung tampil jadi.
class SuccessCheck extends StatefulWidget {
  const SuccessCheck({
    super.key,
    required this.color,
    this.checkColor = Colors.white,
    this.size = 96,
    this.duration = const Duration(milliseconds: 900),
  });

  final Color color;

  /// Warna centang; harus kontras ≥3:1 dengan [color].
  final Color checkColor;
  final double size;
  final Duration duration;

  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else {
      _c.forward();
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
    return Semantics(
      label: 'Berhasil',
      image: true,
      child: SizedBox(
        // Ruang untuk cincin yang memancar sampai 1,5× lingkaran.
        width: s * 1.5,
        height: s * 1.5,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _CheckPainter(_c, widget.color, widget.checkColor, s),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t, this.color, this.checkColor, this.size)
    : super(repaint: t);

  final Animation<double> t;
  final Color color;
  final Color checkColor;
  final double size;

  static const _circle = Interval(0, .45, curve: Curves.easeOutBack);
  static const _check = Interval(.35, .85, curve: Curves.easeOutCubic);
  static const _ring = Interval(.4, 1, curve: Curves.easeOut);

  @override
  void paint(Canvas canvas, Size box) {
    final v = t.value;
    final c = box.center(Offset.zero);
    final r = size / 2;

    // Cincin memancar.
    final ring = _ring.transform(v);
    if (ring > 0 && ring < 1) {
      canvas.drawCircle(
        c,
        r * (1 + .5 * ring),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - ring)
          ..color = color.withValues(alpha: .45 * (1 - ring)),
      );
    }

    // Lingkaran.
    final scale = math.max(0.0, _circle.transform(v));
    if (scale > 0) {
      canvas.drawCircle(c, r * scale, Paint()..color = color);
    }

    // Centang, digambar sepanjang jalurnya.
    final draw = _check.transform(v);
    if (draw <= 0) return;
    final path = Path()
      ..moveTo(c.dx - r * .42, c.dy + r * .02)
      ..lineTo(c.dx - r * .12, c.dy + r * .32)
      ..lineTo(c.dx + r * .45, c.dy - r * .3);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * draw),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .16
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = checkColor,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.color != color ||
      old.checkColor != checkColor ||
      old.size != size ||
      old.t != t;
}
