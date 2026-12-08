import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Route untuk "tab" yang sebenarnya halaman terpisah (mis. Ringkasan →
/// Key Statistics di detail saham). Supaya terasa seperti pindah tab, bukan
/// membuka halaman baru:
/// - halaman baru masuk dari samping searah tab ([dir] 1 = dari kanan,
///   -1 = dari kiri) sambil memudar;
/// - halaman lama bergeser ke arah sebaliknya dan memudar (lewat
///   [delegatedTransition], menggantikan transisi bawaan halaman lama);
/// - strip tab dibungkus [TabStripHero] di kedua halaman sehingga strip
///   "terbang" ke posisi barunya dan garis indikatornya meluncur ke tab tujuan.
///
/// Di iOS/macOS memakai transisi bawaan supaya geser-kembali tetap jalan.
class TabPageRoute<T> extends MaterialPageRoute<T> {
  TabPageRoute({required super.builder, super.settings, this.dir = 1});

  /// Sisi asal halaman ini (1 = kanan, -1 = kiri); saat kembali halaman
  /// keluar ke sisi ini. Bisa diganti sebelum pop lewat [popToTab] supaya
  /// arah keluar mengikuti tab tujuan.
  int dir;

  /// Tutup halaman "tab" ini dan kembalikan [index] tab tujuan ke halaman
  /// di bawahnya. [current] adalah indeks tab halaman ini; arah geser
  /// mengikuti posisi tab tujuan (kiri/kanan).
  static void popToTab(
    BuildContext context,
    int index, {
    required int current,
  }) {
    final route = ModalRoute.of(context);
    if (route is TabPageRoute) route.dir = index < current ? 1 : -1;
    Navigator.of(context).pop(index);
  }

  static const _shift = .12; // fraksi lebar layar

  @override
  Duration get transitionDuration => const Duration(milliseconds: 380);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 320);

  static bool _cupertino(BuildContext context) {
    final p = Theme.of(context).platform;
    return p == TargetPlatform.iOS || p == TargetPlatform.macOS;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_cupertino(context)) {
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
        curve: const Interval(.3, 1, curve: Curves.easeOut),
        reverseCurve: const Interval(.3, 1, curve: Curves.easeIn),
      ),
      child: SlideTransition(
        // dir dibaca tiap frame (bisa berubah sebelum pop).
        position: _DirOffset(
          CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          ),
          (t) => _shift * dir * (1 - t),
        ),
        child: child,
      ),
    );
  }

  /// Cara halaman di bawahnya keluar: geser berlawanan arah + memudar.
  @override
  DelegatedTransitionBuilder? get delegatedTransition => _outgoing;

  late final DelegatedTransitionBuilder _outgoing =
      (context, animation, secondaryAnimation, allowSnapshotting, child) {
        if (_cupertino(context)) return null; // pakai paralaks bawaan
        // Latar halaman di belakang: kedua halaman sempat sama-sama transparan
        // (pudar-silang) dan tepi yang tergeser tidak boleh tampak hitam.
        return ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: FadeTransition(
            opacity: Tween<double>(begin: 1, end: 0).animate(
              CurvedAnimation(
                parent: secondaryAnimation,
                curve: const Interval(0, .35, curve: Curves.easeIn),
                reverseCurve: const Interval(0, .35, curve: Curves.easeOut),
              ),
            ),
            child: SlideTransition(
              position: _DirOffset(
                CurvedAnimation(
                  parent: secondaryAnimation,
                  curve: Curves.easeInCubic,
                  reverseCurve: Curves.easeOutCubic,
                ),
                (t) => -_shift * dir * t,
              ),
              child: child,
            ),
          ),
        );
      };
}

/// Geseran horizontal yang dihitung ulang dari [parent] setiap dibaca.
class _DirOffset extends Animation<Offset>
    with AnimationWithParentMixin<double> {
  _DirOffset(this.parent, this.dx);

  @override
  final Animation<double> parent;
  final double Function(double t) dx;

  @override
  Offset get value => Offset(dx(parent.value), 0);
}

/// Buka halaman "tab" dengan [TabPageRoute]; kalau animasi HP dimatikan,
/// pakai route biasa.
Future<T?> pushTabPage<T>(
  BuildContext context,
  WidgetBuilder page, {
  RouteSettings? settings,
  int dir = 1,
}) {
  final reduce = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push<T>(
    reduce
        ? MaterialPageRoute<T>(builder: page, settings: settings)
        : TabPageRoute<T>(builder: page, settings: settings, dir: dir),
  );
}

/// Pembungkus [Hero] untuk strip tab yang sama di dua halaman. [tabBar]
/// harus memakai [DefaultTabController] atau controller sendiri supaya
/// indeks tab di kedua ujung bisa dibaca saat terbang.
class TabStripHero extends StatelessWidget {
  const TabStripHero({super.key, required this.tag, required this.tabBar});

  final Object tag;
  final TabBar tabBar;

  @override
  Widget build(BuildContext context) => Hero(
    tag: tag,
    transitionOnUserGestures: true,
    flightShuttleBuilder: _tabStripShuttle,
    child: tabBar,
  );
}

int? _indexOf(BuildContext heroContext, TabBar bar) =>
    (bar.controller ?? DefaultTabController.maybeOf(heroContext))?.index;

Widget _tabStripShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection direction,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final fromHero = fromHeroContext.widget as Hero;
  final toHero = toHeroContext.widget as Hero;
  final from = fromHero.child as TabBar;
  final to = toHero.child as TabBar;
  // animation: 0 = halaman bawah, 1 = halaman atas (push maupun pop).
  final push = direction == HeroFlightDirection.push;
  final low = push ? from : to;
  final high = push ? to : from;
  final lowIndex = _indexOf(push ? fromHeroContext : toHeroContext, low) ?? 0;
  final highIndex = _indexOf(push ? toHeroContext : fromHeroContext, high) ?? 0;
  return _TabStripShuttle(
    animation: animation,
    low: low,
    high: high,
    lowIndex: lowIndex,
    highIndex: highIndex,
    lowTheme: Theme.of(push ? fromHeroContext : toHeroContext),
  );
}

class _TabStripShuttle extends StatefulWidget {
  const _TabStripShuttle({
    required this.animation,
    required this.low,
    required this.high,
    required this.lowIndex,
    required this.highIndex,
    required this.lowTheme,
  });

  final Animation<double> animation;
  final TabBar low;
  final TabBar high;
  final int lowIndex;
  final int highIndex;
  final ThemeData lowTheme;

  @override
  State<_TabStripShuttle> createState() => _TabStripShuttleState();
}

class _TabStripShuttleState extends State<_TabStripShuttle>
    with SingleTickerProviderStateMixin {
  late final int _base = widget.lowIndex < widget.highIndex
      ? widget.lowIndex
      : widget.highIndex;
  late final TabController _c = TabController(
    length: widget.high.tabs.length,
    initialIndex: _base,
    vsync: this,
  );
  late final CurvedAnimation _t = CurvedAnimation(
    parent: widget.animation,
    curve: Curves.easeInOutCubic,
  );

  @override
  void initState() {
    super.initState();
    _t.addListener(_slide);
    _slide();
  }

  /// Indikator meluncur dari tab asal ke tab tujuan.
  void _slide() {
    final pos = lerpDouble(widget.lowIndex, widget.highIndex, _t.value)!;
    _c.offset = (pos - _base).clamp(-1.0, 1.0);
  }

  @override
  void dispose() {
    _t.removeListener(_slide);
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  // Warna/gaya bawaan TabBar M3 kalau properti TabBar tidak diisi.
  Color _label(TabBar b, ThemeData th) =>
      b.labelColor ?? th.tabBarTheme.labelColor ?? th.colorScheme.primary;
  Color _unselected(TabBar b, ThemeData th) =>
      b.unselectedLabelColor ??
      th.tabBarTheme.unselectedLabelColor ??
      th.colorScheme.onSurfaceVariant;
  Color _indicator(TabBar b, ThemeData th) =>
      b.indicatorColor ??
      th.tabBarTheme.indicatorColor ??
      th.colorScheme.primary;
  TextStyle? _style(TabBar b, ThemeData th) =>
      b.labelStyle ?? th.tabBarTheme.labelStyle ?? th.textTheme.titleSmall;

  @override
  Widget build(BuildContext context) {
    final hi = Theme.of(context);
    final lo = widget.lowTheme;
    final low = widget.low, high = widget.high;
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final t = _t.value;
        final style = TextStyle.lerp(_style(low, lo), _style(high, hi), t);
        return Material(
          color: hi.colorScheme.surface,
          child: TabBar(
            controller: _c,
            tabs: high.tabs,
            isScrollable: high.isScrollable,
            labelColor: Color.lerp(_label(low, lo), _label(high, hi), t),
            unselectedLabelColor: Color.lerp(
              _unselected(low, lo),
              _unselected(high, hi),
              t,
            ),
            indicatorColor: Color.lerp(
              _indicator(low, lo),
              _indicator(high, hi),
              t,
            ),
            indicatorWeight: lerpDouble(
              low.indicatorWeight,
              high.indicatorWeight,
              t,
            )!,
            labelStyle: style,
            unselectedLabelStyle: style,
            dividerColor: Colors.transparent,
          ),
        );
      },
    );
  }
}
