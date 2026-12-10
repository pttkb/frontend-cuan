import 'package:flutter/material.dart';

/// Tirai sewarna halaman di atas chart WebView (yang tidak bisa dianimasikan Flutter seperti chart
/// lain): menutup sebagian selama [loading], jadi chart lama meredup, lalu membuka perlahan tiap
/// kali [shown] berganti.
class ChartVeil extends StatelessWidget {
  const ChartVeil({super.key, required this.shown, required this.loading});

  /// Isi chart yang sedang tampil, misalnya timeframe-nya.
  final Object? shown;
  final bool loading;

  /// Chart lama tetap terlihat 45%, sama seperti di detail saham.
  static const double _dim = .55;

  /// Diam dulu 100 ms supaya WebView sempat menggambar isi baru, lalu memudar 300 ms.
  static const Duration _duration = Duration(milliseconds: 400);
  static const Curve _curve = Interval(.25, 1, curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final Color color = Theme.of(context).scaffoldBackgroundColor;
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        key: ValueKey<Object?>(shown), // isi baru = tirai baru, mulai tertutup
        tween: Tween<double>(begin: 1, end: loading ? _dim : 0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : _duration,
        curve: _curve,
        // Terbuka penuh: jangan menggambar apa pun, lapisan di atas WebView tetap dibayar tiap frame.
        builder: (_, double closed, _) => closed == 0
            ? const SizedBox.expand()
            : ColoredBox(
                color: color.withValues(alpha: closed),
                child: const SizedBox.expand(),
              ),
      ),
    );
  }
}
