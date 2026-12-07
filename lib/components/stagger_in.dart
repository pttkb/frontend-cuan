import 'dart:async';

import 'package:flutter/material.dart';

/// Membuat item daftar muncul bertahap: naik sedikit sambil memudar, dengan
/// jeda [step] × [index]. Kalau [animate] false (mis. baris yang baru
/// tergulir masuk, atau animasi HP dimatikan) item langsung tampil.
class StaggerIn extends StatefulWidget {
  const StaggerIn({
    super.key,
    required this.index,
    required this.child,
    this.animate = true,
    this.step = const Duration(milliseconds: 45),
    this.duration = const Duration(milliseconds: 380),
    this.offset = 14,
  });

  final int index;
  final Widget child;
  final bool animate;
  final Duration step;
  final Duration duration;
  final double offset;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    if (!widget.animate) {
      _c.value = 1;
      return;
    }
    final wait = widget.step * widget.index;
    if (wait == Duration.zero) {
      _c.forward();
    } else {
      _delay = Timer(wait, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _delay?.cancel();
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: curved,
      child: widget.child,
      builder: (context, child) {
        final v = curved.value;
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, widget.offset * (1 - v)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Mencatat kapan sebuah daftar pertama kali punya data, untuk memutuskan
/// baris mana yang ikut animasi masuk: hanya [maxItems] baris pertama yang
/// dibangun dalam [window] sejak data pertama tampil. Baris yang baru
/// tergulir masuk belakangan tampil biasa.
class StaggerWindow {
  StaggerWindow({
    this.maxItems = 10,
    this.window = const Duration(milliseconds: 700),
  });

  final int maxItems;
  final Duration window;
  DateTime? _firstShown;

  /// Panggil setiap build dengan status data saat ini.
  void mark({required bool hasData}) {
    if (hasData) {
      _firstShown ??= DateTime.now();
    } else {
      _firstShown = null; // data hilang (mis. error) → boleh animasi lagi
    }
  }

  bool shouldAnimate(int index) {
    final t = _firstShown;
    if (t == null || index >= maxItems) return false;
    return DateTime.now().difference(t) < window;
  }
}
