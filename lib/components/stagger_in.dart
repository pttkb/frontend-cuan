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
  // Dibuat sekali (bukan di build): CurvedAnimation menempel listener ke _c.
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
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
    _curved.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Pudar lewat FadeTransition: diperbarui di tahap paint tanpa build ulang.
    // Hanya Transform kecil yang dibangun ulang per frame; isi (child) tidak.
    return FadeTransition(
      opacity: _curved,
      child: AnimatedBuilder(
        animation: _curved,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, widget.offset * (1 - _curved.value)),
          child: child,
        ),
      ),
    );
  }
}

/// Mencatat kapan sebuah daftar pertama kali punya data, untuk memutuskan
/// baris mana yang ikut animasi masuk: baris yang dibangun dalam [window]
/// sejak data pertama tampil (yaitu yang terlihat di layar pertama, plus
/// sedikit cadangan di bawahnya). Baris yang baru tergulir masuk belakangan
/// tampil biasa.
///
/// [maxItems] hanya pengaman dan harus melebihi jumlah baris yang muat di
/// layar tertinggi. Kalau terlalu kecil, baris bawah yang masih terlihat
/// tampil duluan sementara baris di atasnya masih menunggu giliran.
class StaggerWindow {
  StaggerWindow({
    this.maxItems = 30,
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
