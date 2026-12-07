import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Spinner Cuan: busur berekor (memudar ke belakang) yang berputar sambil
/// memanjang-memendek, di atas cincin tipis. Pengganti CircularProgressIndicator.
///
/// - [CuanSpinner] ukuran standar.
/// - [CuanSpinner.inline] kecil (16) dengan garis tipis, untuk tombol/baris teks.
///
/// Warna bawaan `primary` (teal); isi [color] untuk latar berwarna.
///
/// Kalau animasi HP dimatikan, busur tampil diam.
class CuanSpinner extends StatefulWidget {
  final double size;
  final double? strokeWidth;
  final Color? color;
  final String semanticsLabel;

  const CuanSpinner({
    super.key,
    this.size = 32,
    this.strokeWidth,
    this.color,
    this.semanticsLabel = 'Memuat',
  });

  const CuanSpinner.inline({
    super.key,
    this.size = 16,
    this.color,
    this.semanticsLabel = 'Memproses',
  }) : strokeWidth = 2.2;

  @override
  State<CuanSpinner> createState() => _CuanSpinnerState();
}

class _CuanSpinnerState extends State<CuanSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c
        ..stop()
        ..value = .3;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    final stroke = widget.strokeWidth ?? (widget.size / 9).clamp(2.0, 5.0);

    return Semantics(
      label: widget.semanticsLabel,
      child: SizedBox.square(
        dimension: widget.size,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _CometPainter(progress: _c, color: color, stroke: stroke),
          ),
        ),
      ),
    );
  }
}

class _CometPainter extends CustomPainter {
  final Animation<double> progress;
  final Color color;
  final double stroke;

  _CometPainter({
    required this.progress,
    required this.color,
    required this.stroke,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    // Panjang busur bernapas 0.18–0.72 putaran; kepala berputar 2x per siklus
    // dengan sedikit percepatan supaya terasa hidup, bukan mekanis.
    final breathe = (1 - math.cos(t * math.pi * 2)) / 2; // 0..1..0
    final sweep =
        math.pi * 2 * (.18 + .54 * Curves.easeInOut.transform(breathe));
    final head =
        math.pi * 2 * (2 * t + .08 * math.sin(t * math.pi * 4)) - math.pi / 2;
    paintCuanComet(canvas, size, color, stroke, head: head, sweep: sweep);
  }

  @override
  bool shouldRepaint(_CometPainter old) =>
      old.color != color || old.stroke != stroke;
}

/// Gambar busur komet Cuan: cincin tipis + busur sepanjang [sweep] radian
/// yang memudar ke belakang, kepalanya di sudut [head] (radian, 0 = arah jam 3).
/// Dipakai [CuanSpinner] dan indikator tarik [CuanRefresh].
void paintCuanComet(
  Canvas canvas,
  Size size,
  Color color,
  double stroke, {
  required double head,
  required double sweep,
  double trackOpacity = .12,
}) {
  final rect = Offset.zero & size;
  final arcRect = rect.deflate(stroke / 2);
  final center = rect.center;

  // Cincin tipis sebagai jalur.
  canvas.drawArc(
    arcRect,
    0,
    math.pi * 2,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = color.withValues(alpha: trackOpacity),
  );
  if (sweep <= 0) return;

  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(head - sweep);
  canvas.translate(-center.dx, -center.dy);

  final f = sweep / (math.pi * 2);
  canvas.drawArc(
    arcRect,
    0,
    sweep,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt
      ..shader = SweepGradient(
        // Setelah kepala transparan lagi; tanpa ini warna penuh "membungkus"
        // ke sudut 0 dan muncul titik samar di ujung ekor.
        colors: [color.withValues(alpha: 0), color, color.withValues(alpha: 0)],
        stops: [0, f, math.min(f + .001, 1)],
      ).createShader(rect),
  );

  // Kepala bulat penuh supaya ujung depan tegas.
  final r = arcRect.width / 2;
  canvas.drawCircle(
    Offset(center.dx + r * math.cos(sweep), center.dy + r * math.sin(sweep)),
    stroke / 2,
    Paint()..color = color,
  );
  canvas.restore();
}
