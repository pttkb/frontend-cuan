import 'package:cuan_app/styles/market_colors.dart';
import 'package:flutter/material.dart';

/// Teks harga yang "berdetak" saat nilainya berubah (harga live):
/// angka lama keluar dan angka baru masuk searah perubahan (naik = dari
/// bawah, turun = dari atas), lalu latar berkedip hijau/merah dan memudar.
///
/// [id] menandai milik siapa harga ini (mis. ticker). Kalau [id] berganti
/// (baris daftar dipakai ulang untuk saham lain), tidak dianggap perubahan
/// harga sehingga tidak berkedip.
class LivePriceText extends StatefulWidget {
  const LivePriceText({
    super.key,
    required this.value,
    required this.text,
    this.id,
    this.style,
    this.upColor,
    this.downColor,
  });

  final double? value;
  final String text;
  final Object? id;
  final TextStyle? style;

  /// Kosong: warna naik/turun dari [MarketColors].
  final Color? upColor;
  final Color? downColor;

  static const flashDuration = Duration(milliseconds: 900);
  static const rollDuration = Duration(milliseconds: 280);

  @override
  State<LivePriceText> createState() => _LivePriceTextState();
}

class _LivePriceTextState extends State<LivePriceText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: LivePriceText.flashDuration,
    value: 1, // 1 = sudah pudar (tidak ada kedip)
  );

  /// 1 = naik, -1 = turun, 0 = belum pernah berubah.
  int _dir = 0;

  @override
  void didUpdateWidget(LivePriceText old) {
    super.didUpdateWidget(old);
    final a = old.value, b = widget.value;
    if (old.id != widget.id || a == null || b == null || a == b) return;
    _dir = b > a ? 1 : -1;
    if (!MediaQuery.disableAnimationsOf(context)) _flash.forward(from: 0);
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  Color _dirColor(BuildContext context) {
    final m = MarketColors.of(context);
    return _dir >= 0 ? (widget.upColor ?? m.up) : (widget.downColor ?? m.down);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final text = Text(
      widget.text,
      key: ValueKey('${widget.id}|${widget.text}'),
      style: widget.style,
      maxLines: 1,
      softWrap: false,
    );

    return AnimatedBuilder(
      animation: _flash,
      builder: (context, child) {
        // Kedip: kuat di awal, memudar dengan kurva keluar.
        final a = (1 - Curves.easeOut.transform(_flash.value)) * .22;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: a > 0.005 ? _dirColor(context).withValues(alpha: a) : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: child,
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        child: ClipRect(
          child: reduce
              ? text
              : AnimatedSwitcher(
                  duration: LivePriceText.rollDuration,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerRight,
                    children: [...previous, ?current],
                  ),
                  transitionBuilder: (child, anim) {
                    final incoming = child.key == text.key;
                    // Naik: baru masuk dari bawah, lama keluar ke atas.
                    final from = Offset(0, _dir >= 0 ? .9 : -.9);
                    final to = Offset(0, _dir >= 0 ? -.9 : .9);
                    final offset = incoming
                        ? Tween(begin: from, end: Offset.zero).animate(anim)
                        // anim berjalan 1→0 untuk anak yang keluar
                        : Tween(begin: to, end: Offset.zero).animate(anim);
                    return FadeTransition(
                      opacity: anim,
                      child: SlideTransition(position: offset, child: child),
                    );
                  },
                  child: text,
                ),
        ),
      ),
    );
  }
}
