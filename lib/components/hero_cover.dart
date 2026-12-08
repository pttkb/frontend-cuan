import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import 'curve_cache.dart';

/// Gambar cover (journal, playlist, part video) yang bisa "terbang" lewat
/// [CoverHero] dari kartu ke halaman tujuan.
///
/// - [scrim] 0..1: kekuatan gradien gelap bawah (kartu = 1).
/// - [blur]: sigma blur (mis. konten premium terkunci = 3).
/// - [radius]: sudut membulat (header selebar layar = 0).
/// Saat terbang, [heroCoverShuttle] menganimasikan ketiganya dari bentuk asal
/// ke bentuk tujuan.
class HeroCover extends StatelessWidget {
  const HeroCover({
    super.key,
    required this.url,
    this.scrim = 0,
    this.blur = 0,
    this.radius = 16,
    this.scrimTop = .08,
    this.scrimBottom = .55,
    this.fallbackIcon = Icons.image_outlined,
    this.blurOpacity = 1,
  });

  final String url;
  final double scrim;
  final double blur;
  final double radius;
  final double scrimTop;
  final double scrimBottom;
  final IconData fallbackIcon; // tampil kalau gambar gagal dimuat

  /// 0..1: seberapa tampak versi blur di atas gambar tajam. Dipakai saat
  /// terbang supaya blur (mahal) hanya digambar di ujung yang memang blur.
  final double blurOpacity;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget image() => Image.network(
      url,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => ColoredBox(
        color: cs.surfaceContainerHighest,
        child: Center(
          child: Icon(
            fallbackIcon,
            size: 36,
            color: cs.onSurfaceVariant.withValues(alpha: .5),
          ),
        ),
      ),
    );
    Widget blurred() => ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
      child: image(),
    );
    Widget img;
    if (blur <= 0.01 || blurOpacity <= 0.01) {
      img = image();
    } else if (blurOpacity >= .99) {
      img = blurred();
    } else {
      img = Stack(
        fit: StackFit.expand,
        children: [
          image(),
          Opacity(opacity: blurOpacity, child: blurred()),
        ],
      );
    }
    final content = Stack(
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
                  Colors.black.withValues(alpha: scrimTop * scrim),
                  Colors.black.withValues(alpha: scrimBottom * scrim),
                ],
              ),
            ),
          ),
      ],
    );
    if (radius <= 0.01) return ClipRect(child: content);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: content,
    );
  }
}

/// Tag hero cover. [section] wajib berbeda per daftar di satu halaman, karena
/// item yang sama bisa muncul di beberapa daftar (mis. "All Classes" dan
/// "Free"); [scope] memisahkan jenis konten (journal, playlist, part).
String heroCoverTag(String scope, String section, String id) =>
    '$scope:$section:$id';

/// [Hero] untuk [HeroCover]. Pasang di kartu asal dan di halaman tujuan dengan
/// [tag] yang sama. Kalau [tag] null, cover tampil biasa tanpa hero (mis.
/// halaman dibuka dari tempat lain).
class CoverHero extends StatelessWidget {
  const CoverHero({super.key, required this.tag, required this.child});

  final String? tag;
  final HeroCover child;

  @override
  Widget build(BuildContext context) {
    if (tag == null) return child;
    return Hero(
      tag: tag!,
      transitionOnUserGestures: true,
      flightShuttleBuilder: heroCoverShuttle,
      child: child,
    );
  }
}

/// Flight shuttle: membaca [HeroCover] di kedua ujung lalu menganimasikan
/// gradien, blur, dan sudut. `animation` naik 0→1 saat push dan turun 1→0
/// saat pop, jadi bentuk "bawah" (kartu) ada di 0 dan bentuk "atas"
/// (halaman tujuan) di 1 untuk kedua arah.
Widget heroCoverShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection direction,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final from = (fromHeroContext.widget as Hero).child;
  final to = (toHeroContext.widget as Hero).child;
  if (from is! HeroCover || to is! HeroCover) {
    return direction == HeroFlightDirection.push ? to : from;
  }
  final low = direction == HeroFlightDirection.push ? from : to;
  final high = direction == HeroFlightDirection.push ? to : from;
  // drive(): tanpa listener permanen ke animasi route (beda CurvedAnimation).
  final curved = animation.drive(CurveTween(curve: Curves.easeInOutCubic));
  // Blur dihitung ulang tiap frame selama cover bergerak dan berubah ukuran,
  // dan itu mahal di HP lama. Jadi sigma tidak dianimasikan: blur hanya
  // muncul (memudar) saat cover hampir mendarat di ujung yang memang blur.
  // Dihitung dari `animation` hero (sudah fastOutSlowIn), bukan `curved`:
  // >0.9 berarti cover sudah bergeser kurang dari 10% dari posisi akhirnya.
  final sigma = low.blur > high.blur ? low.blur : high.blur;
  final lowBlurred = low.blur > .01, highBlurred = high.blur > .01;
  const nearLow = Interval(0, .1), nearHigh = Interval(.9, 1);
  return AnimatedBuilder(
    animation: curved,
    builder: (context, _) {
      final t = curved.value;
      final presence = [
        if (lowBlurred) 1 - nearLow.transform(animation.value),
        if (highBlurred) nearHigh.transform(animation.value),
        0.0,
      ].reduce((a, b) => a > b ? a : b);
      return HeroCover(
        url: high.url,
        scrim: lerpDouble(low.scrim, high.scrim, t)!,
        blur: sigma,
        blurOpacity: presence,
        radius: lerpDouble(low.radius, high.radius, t)!,
        scrimTop: lerpDouble(low.scrimTop, high.scrimTop, t)!,
        scrimBottom: lerpDouble(low.scrimBottom, high.scrimBottom, t)!,
        fallbackIcon: high.fallbackIcon,
      );
    },
  );
}

/// Route halaman tujuan hero: di Android memudar (cover yang terbang jadi
/// fokus), di iOS tetap transisi bawaan supaya geser-kembali tetap jalan.
class HeroCoverRoute<T> extends MaterialPageRoute<T> {
  HeroCoverRoute({required super.builder, super.settings});

  final _curves = CurveCache();

  @override
  void dispose() {
    _curves.dispose();
    super.dispose();
  }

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
      opacity: _curves.get(
        animation,
        const Interval(0, .55, curve: Curves.easeOut),
        const Interval(.25, 1, curve: Curves.easeIn),
      ),
      child: child,
    );
  }
}

/// Buka [page] dengan [HeroCoverRoute]; kalau animasi HP dimatikan, pakai
/// route biasa tanpa cover terbang & fade.
Future<T?> pushHeroCover<T>(
  BuildContext context,
  WidgetBuilder page, {
  RouteSettings? settings,
}) {
  final reduce = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push<T>(
    reduce
        ? MaterialPageRoute<T>(builder: page, settings: settings)
        : HeroCoverRoute<T>(builder: page, settings: settings),
  );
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
    // drive(): listener ke animasi route hanya selama widget ini terpasang
    // (CurvedAnimation di build menumpuk listener tiap build).
    final curved = anim.drive(
      CurveTween(curve: Interval(start, end, curve: Curves.easeOutCubic)),
    );
    // Struktur widget selalu sama supaya state anak (mis. isi HTML) tidak
    // dibuat ulang saat animasi selesai. Pudar lewat FadeTransition (tahap
    // paint, tanpa build ulang); hanya Transform kecil yang dibangun ulang.
    return FadeTransition(
      opacity: curved,
      child: AnimatedBuilder(
        animation: curved,
        child: child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, offset * (1 - curved.value)),
          child: child,
        ),
      ),
    );
  }
}
