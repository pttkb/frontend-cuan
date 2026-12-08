import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pull-to-refresh Cuan, pengganti [RefreshIndicator] (pemakaiannya sama:
/// `CuanRefresh(onRefresh: ..., child: listView)`).
///
/// - Saat ditarik, bulatan turun dari atas dan busur komet memanjang mengikuti
///   jarak tarikan; lewat batas pemicu, HP bergetar halus sekali.
/// - Dilepas setelah batas: bulatan berhenti di posisi istirahat dan busur
///   berputar seperti [CuanSpinner] sampai [onRefresh] selesai, lalu mengecil.
/// - Dilepas sebelum batas: bulatan kembali naik, tidak memuat apa pun.
///
/// Child harus bisa di-scroll walau isinya pendek
/// (`physics: AlwaysScrollableScrollPhysics()`), sama seperti RefreshIndicator.
class CuanRefresh extends StatefulWidget {
  final Widget child;
  final RefreshCallback onRefresh;
  final ScrollNotificationPredicate notificationPredicate;

  const CuanRefresh({
    super.key,
    required this.child,
    required this.onRefresh,
    this.notificationPredicate = defaultScrollNotificationPredicate,
  });

  @override
  State<CuanRefresh> createState() => _CuanRefreshState();
}

enum _Mode { idle, drag, armed, refresh, done }

class _CuanRefreshState extends State<CuanRefresh>
    with TickerProviderStateMixin {
  static const double _size = 40; // diameter bulatan
  static const double _trigger = 100; // jarak tarik jari untuk memicu refresh
  static const double _maxTravel = 140; // batas turun bulatan (sisi bawahnya)
  static const double _restTravel = 72; // posisi bulatan selama memuat

  _Mode _mode = _Mode.idle;
  double _drag = 0; // jarak tarik jari (px)
  double _travel = 0; // posisi sisi bawah bulatan dari atas (px)

  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  )..addListener(_onSettleTick);
  double _settleFrom = 0;
  double _settleTo = 0;

  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  @override
  void dispose() {
    _settle.dispose();
    _exit.dispose();
    super.dispose();
  }

  // Makin jauh ditarik makin berat (seperti karet), tidak pernah lewat _maxTravel.
  static double _damp(double drag) =>
      drag <= 0 ? 0 : _maxTravel * (1 - math.exp(-drag / _maxTravel));

  double get _progress => (_drag / _trigger).clamp(0.0, 1.0);

  void _onSettleTick() {
    setState(() {
      _travel = lerpDouble(
        _settleFrom,
        _settleTo,
        Curves.easeOutCubic.transform(_settle.value),
      )!;
    });
  }

  void _animateTravelTo(double to) {
    _settleFrom = _travel;
    _settleTo = to;
    _settle.forward(from: 0);
  }

  bool _onScroll(ScrollNotification n) {
    if (!widget.notificationPredicate(n)) return false;
    if (n.metrics.axisDirection != AxisDirection.down) return false;
    final atTop = n.metrics.extentBefore == 0;

    if (_mode == _Mode.idle && atTop) {
      final userDrag = switch (n) {
        ScrollStartNotification(:final dragDetails) => dragDetails != null,
        ScrollUpdateNotification(:final dragDetails) => dragDetails != null,
        OverscrollNotification(:final dragDetails) => dragDetails != null,
        _ => false,
      };
      if (userDrag) {
        _settle.stop();
        _mode = _Mode.drag;
        _drag = 0;
      }
    }

    if (_mode != _Mode.drag && _mode != _Mode.armed) return false;

    if (n is OverscrollNotification) {
      // overscroll negatif = jari menarik ke bawah melewati puncak (Android).
      if (n.dragDetails != null) _drag -= n.overscroll;
    } else if (n is ScrollUpdateNotification) {
      if (n.dragDetails == null) {
        _release(); // jari diangkat, mulai fling/bounce
        return false;
      }
      // Bouncing (iOS): menarik ke bawah = scrollDelta negatif.
      // Clamping: jari naik lagi = isi ter-scroll, bulatan ikut naik.
      _drag -= n.scrollDelta ?? 0;
      if (!atTop && _drag <= 0) {
        _cancel();
        return false;
      }
    } else if (n is ScrollEndNotification) {
      _release();
      return false;
    }

    _drag = math.max(0, _drag);
    final armed = _drag >= _trigger;
    if (armed && _mode == _Mode.drag) {
      HapticFeedback.lightImpact();
    }
    setState(() {
      _mode = armed ? _Mode.armed : _Mode.drag;
      _travel = _damp(_drag);
    });
    return false;
  }

  // Sembunyikan efek glow/stretch bawaan selama bulatan sedang ditarik.
  bool _onOverscrollIndicator(OverscrollIndicatorNotification n) {
    if (n.leading && (_mode == _Mode.drag || _mode == _Mode.armed)) {
      n.disallowIndicator();
    }
    return false;
  }

  void _release() {
    if (_mode == _Mode.armed) {
      _refresh();
    } else {
      _cancel();
    }
  }

  void _cancel() {
    setState(() {
      _mode = _Mode.idle;
      _drag = 0;
    });
    _animateTravelTo(0);
  }

  Future<void> _refresh() async {
    setState(() => _mode = _Mode.refresh);
    _animateTravelTo(_restTravel);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) await _dismiss();
    }
  }

  Future<void> _dismiss() async {
    setState(() => _mode = _Mode.done);
    await _exit.forward(from: 0);
    if (!mounted) return;
    setState(() {
      _mode = _Mode.idle;
      _drag = 0;
      _travel = 0;
    });
    _exit.reset();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _mode != _Mode.idle || _travel > 0;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: NotificationListener<OverscrollIndicatorNotification>(
        onNotification: _onOverscrollIndicator,
        child: Stack(
          children: [
            widget.child,
            if (visible)
              Positioned(
                top: _travel - _size,
                left: 0,
                right: 0,
                child: Center(child: _indicator(context)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _indicator(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final loading = _mode == _Mode.refresh || _mode == _Mode.done;
    final pulling = _mode == _Mode.drag || _mode == _Mode.armed;

    final Widget arc = loading
        ? const CuanSpinner(size: 22, semanticsLabel: 'Memuat ulang')
        : CustomPaint(
            size: const Size.square(22),
            painter: _PullPainter(
              progress: _progress,
              overshoot: math.max(0, _drag - _trigger) / _trigger,
              color: cs.primary,
            ),
          );

    return ScaleTransition(
      scale: Tween<double>(
        begin: 1,
        end: 0,
        // drive(): CurvedAnimation di build menempel listener baru ke _exit
        // setiap frame tarikan (build ulang tiap geser jari).
      ).animate(_exit.drive(CurveTween(curve: Curves.easeInBack))),
      child: Opacity(
        // Saat mulai ditarik bulatan muncul perlahan, bukan tiba-tiba.
        opacity: pulling ? (_progress * 2).clamp(0.0, 1.0) : 1,
        child: Container(
          width: _size,
          height: _size,
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .18),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: arc,
        ),
      ),
    );
  }
}

/// Busur selama ditarik: memanjang sampai 0.8 putaran saat mencapai batas,
/// ikut berputar setengah putaran; tarikan lewat batas memutarnya lebih jauh.
class _PullPainter extends CustomPainter {
  final double progress;
  final double overshoot;
  final Color color;

  const _PullPainter({
    required this.progress,
    required this.overshoot,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    paintCuanComet(
      canvas,
      size,
      color,
      2.5,
      head: -math.pi / 2 + math.pi * (progress + overshoot),
      sweep: math.pi * 2 * .8 * Curves.easeOut.transform(progress),
    );
  }

  @override
  bool shouldRepaint(_PullPainter old) =>
      old.progress != progress ||
      old.overshoot != overshoot ||
      old.color != color;
}
