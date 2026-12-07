import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

/// Gambar cover journal yang dipakai bersama oleh kartu di halaman Journal dan
/// cover di halaman isi, supaya bisa "terbang" lewat [Hero].
///
/// - [scrim] 0..1: gradien gelap bawah (kartu = 1, halaman isi = 0).
/// - [blur]: sigma blur (premium terkunci di halaman isi = 3).
/// Saat terbang, [journalCoverFlight] menganimasikan kedua nilai itu.
class JournalCover extends StatelessWidget {
  const JournalCover({
    super.key,
    required this.url,
    this.scrim = 0,
    this.blur = 0,
    this.radius = 16,
  });

  final String url;
  final double scrim;
  final double blur;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget img = Image.network(
      url,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => ColoredBox(
        color: cs.surfaceContainerHighest,
        child: Center(
          child: Icon(
            Icons.menu_book_rounded,
            size: 36,
            color: cs.onSurfaceVariant.withValues(alpha: .5),
          ),
        ),
      ),
    );
    if (blur > 0.01) {
      img = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: img,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          img,
          if (scrim > 0.01)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: .08 * scrim),
                    Colors.black.withValues(alpha: .55 * scrim),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tag hero cover journal. [section] wajib berbeda per daftar, karena journal
/// yang sama bisa muncul di "All Classes" dan "Free"/"Premium" sekaligus.
String journalCoverTag(String section, String journalId) =>
    'journal-cover:$section:$journalId';

/// Flight shuttle: dari kartu (gradien penuh, tanpa blur) ke halaman isi
/// (tanpa gradien, blur kalau terkunci). `animation` naik 0→1 saat push dan
/// turun 1→0 saat pop, jadi kembali ke kartu otomatis terbalik.
HeroFlightShuttleBuilder journalCoverFlight({
  required String url,
  required double toBlur,
}) {
  return (context, animation, direction, fromCtx, toCtx) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeInOutCubic,
    );
    return AnimatedBuilder(
      animation: curved,
      builder: (context, _) {
        final t = curved.value;
        return JournalCover(
          url: url,
          scrim: 1 - t,
          blur: lerpDouble(0, toBlur, t)!,
        );
      },
    );
  };
}

/// Route halaman isi journal: di Android memudar (cover yang terbang jadi
/// fokus), di iOS tetap transisi bawaan supaya geser-kembali tetap jalan.
class JournalPageRoute<T> extends MaterialPageRoute<T> {
  JournalPageRoute({required super.builder});

  @override
  Duration get transitionDuration => const Duration(milliseconds: 460);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 360);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: const Interval(0, .55, curve: Curves.easeOut),
        reverseCurve: const Interval(.25, 1, curve: Curves.easeIn),
      ),
      child: child,
    );
  }
}

/// Muncul bertahap (naik sedikit + memudar) mengikuti animasi route halaman
/// ini. Saat kembali, animasi berjalan terbalik dengan sendirinya.
/// [start]/[end] adalah potongan 0..1 dari durasi transisi route.
class RouteReveal extends StatelessWidget {
  const RouteReveal({
    super.key,
    required this.child,
    this.start = .35,
    this.end = 1,
    this.offset = 18,
  });

  final Widget child;
  final double start;
  final double end;
  final double offset;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final anim = route?.animation;
    if (anim == null || MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(
      parent: anim,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: curved,
      child: child,
      builder: (context, child) {
        final v = curved.value;
        // Struktur widget selalu sama supaya state anak (mis. isi HTML) tidak
        // dibuat ulang saat animasi selesai. Opacity 1 tidak membuat layer.
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, offset * (1 - v)),
            child: child,
          ),
        );
      },
    );
  }
}
