import 'package:flutter/material.dart';

/// Isi tab menu bawah (fondasi F7). Pengganti `FadeThroughSwitcher` yang
/// membuat ulang halaman setiap pindah tab.
///
/// - Halaman dibangun saat tab pertama kali dibuka, lalu tetap hidup:
///   posisi scroll, filter, kata kunci, dan data tidak hilang, dan tidak
///   dimuat ulang saat kembali.
/// - Halaman yang tidak aktif disembunyikan ([Offstage]), animasinya
///   dihentikan ([TickerMode]), dan tidak bisa difokus.
/// - Pindah tab tetap "fade-through": halaman lama memudar cepat (35%
///   pertama waktu), lalu halaman baru masuk memudar sambil membesar tipis.
/// - Halaman bisa tahu apakah tab-nya sedang aktif lewat [TabActive.of]
///   (mis. Home menghentikan harga live saat tab lain dibuka).
class LazyTabStack extends StatefulWidget {
  const LazyTabStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 300),
  });

  final int index;
  final List<Widget> children;
  final Duration duration;

  @override
  State<LazyTabStack> createState() => _LazyTabStackState();
}

class _LazyTabStackState extends State<LazyTabStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  late final Set<int> _built = {widget.index};
  int? _previous;

  late final Animation<double> _inOpacity = _c.drive(
    CurveTween(curve: const Interval(.35, 1, curve: Curves.easeOutCubic)),
  );
  late final Animation<double> _inScale = _inOpacity.drive(
    Tween(begin: .94, end: 1.0),
  );
  late final Animation<double> _outOpacity = _c
      .drive(CurveTween(curve: const Interval(0, .35, curve: Curves.easeIn)))
      .drive(Tween(begin: 1.0, end: 0.0));

  @override
  void didUpdateWidget(LazyTabStack old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _built.add(widget.index);
    _previous = old.index;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
      _previous = null;
    } else {
      _c.forward(from: 0).whenCompleteOrCancel(() {
        if (mounted) setState(() => _previous = null);
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _built.contains(i) ? _page(i) : SizedBox.shrink(key: ValueKey(i)),
      ],
    );
  }

  Widget _page(int i) {
    final active = i == widget.index;
    final leaving = i == _previous;
    // Struktur pembungkus selalu sama untuk setiap halaman supaya halaman
    // tidak dibuat ulang saat perannya berubah (aktif / keluar / diam).
    return KeyedSubtree(
      key: ValueKey(i),
      child: Offstage(
        offstage: !active && !leaving,
        child: TickerMode(
          enabled: active,
          child: ExcludeFocus(
            excluding: !active,
            child: IgnorePointer(
              ignoring: !active,
              child: FadeTransition(
                opacity: active
                    ? _inOpacity
                    : leaving
                    ? _outOpacity
                    : kAlwaysCompleteAnimation,
                child: ScaleTransition(
                  scale: active ? _inScale : kAlwaysCompleteAnimation,
                  child: TabActive(active: active, child: widget.children[i]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Apakah tab menu bawah yang memuat widget ini sedang aktif. Di luar
/// [LazyTabStack] selalu true.
class TabActive extends InheritedWidget {
  const TabActive({super.key, required this.active, required super.child});

  final bool active;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabActive>()?.active ?? true;

  @override
  bool updateShouldNotify(TabActive old) => old.active != active;
}
