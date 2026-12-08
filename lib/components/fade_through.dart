import 'package:flutter/material.dart';

/// Ganti isi dengan pola "fade-through" (Material motion): isi lama memudar
/// cepat, lalu isi baru masuk sambil memudar dan membesar tipis (94% → 100%).
/// Dipakai untuk pindah tab menu bawah, yang isinya tidak berhubungan satu
/// sama lain (jadi tidak digeser ke samping).
///
/// [child] wajib punya key berbeda untuk setiap isi (mis. `ValueKey(index)`).
/// Hanya opacity dan transform yang dianimasikan; tidak ada layout per frame.
class FadeThroughSwitcher extends StatelessWidget {
  const FadeThroughSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 300),
  });

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedSwitcher(
      duration: duration,
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      // Struktur Fade > Scale > isi harus sama untuk isi yang masuk dan
      // keluar: kalau berbeda, halaman yang sedang keluar dibuat ulang dari
      // nol (state hilang, data dimuat lagi) di tengah transisi.
      transitionBuilder: (c, anim) {
        final incoming = c.key == child.key;
        final Animation<double> opacity;
        final Animation<double> scale;
        if (incoming) {
          // Masuk setelah isi lama hilang (35% pertama waktu).
          final t = anim.drive(
            CurveTween(
              curve: const Interval(.35, 1, curve: Curves.easeOutCubic),
            ),
          );
          opacity = t;
          scale = t.drive(Tween(begin: .94, end: 1.0));
        } else {
          // Keluar: anim berjalan 1→0; habis di 35% pertama waktu.
          opacity = anim.drive(
            CurveTween(curve: const Interval(.65, 1, curve: Curves.easeIn)),
          );
          scale = const AlwaysStoppedAnimation(1.0);
        }
        return FadeTransition(
          opacity: opacity,
          child: ScaleTransition(scale: scale, child: c),
        );
      },
      child: child,
    );
  }
}
