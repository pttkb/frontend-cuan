import 'package:flutter/material.dart';

/// Skeleton memudar silang ke konten asli begitu data siap, alih-alih
/// berganti mendadak.
///
/// [content] hanya dibangun saat [loading] false, jadi aman memakai data
/// yang baru ada setelah termuat. Kalau animasi HP dimatikan, langsung
/// berganti.
class LoadingFade extends StatelessWidget {
  const LoadingFade({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.content,
    this.duration = const Duration(milliseconds: 260),
  });

  final bool loading;
  final Widget skeleton;
  final WidgetBuilder content;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : duration,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      // Keduanya mengisi ruang penuh selama bertumpuk.
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: loading
          ? KeyedSubtree(key: const ValueKey('skeleton'), child: skeleton)
          : KeyedSubtree(
              key: const ValueKey('content'),
              child: Builder(builder: content),
            ),
    );
  }
}
