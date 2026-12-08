import 'package:flutter/material.dart';

/// Memunculkan lagi header yang terlipat (scroll luar [NestedScrollView])
/// setiap kali tab [DefaultTabController] berpindah.
///
/// Tanpa ini, setelah menggulir tab yang panjang (mis. Informasi Broker) lalu
/// pindah ke tab pendek (Ringkasan), header tetap terlipat sehingga tab baru
/// tampak hampir kosong. Pasang di bawah [DefaultTabController] dan berikan
/// [outer] yang sama dengan `NestedScrollView.controller`.
///
/// [ignore]: indeks tab yang tidak memicu (mis. tab yang sebenarnya membuka
/// halaman terpisah, sehingga TabBar hanya singgah sebentar di situ).
class ExpandHeaderOnTabChange extends StatefulWidget {
  const ExpandHeaderOnTabChange({
    super.key,
    required this.outer,
    required this.child,
    this.ignore = const {},
  });

  final ScrollController outer;
  final Widget child;
  final Set<int> ignore;

  static const duration = Duration(milliseconds: 320);

  @override
  State<ExpandHeaderOnTabChange> createState() =>
      _ExpandHeaderOnTabChangeState();
}

class _ExpandHeaderOnTabChangeState extends State<ExpandHeaderOnTabChange> {
  TabController? _tabs;
  int? _last;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.of(context);
    if (tabs == _tabs) return;
    _tabs?.removeListener(_onTab);
    _tabs = tabs..addListener(_onTab);
    _last = tabs.index;
  }

  void _onTab() {
    final i = _tabs!.index;
    if (widget.ignore.contains(i) || i == _last) return;
    _last = i;
    final outer = widget.outer;
    if (!outer.hasClients || outer.offset <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      outer.jumpTo(0);
    } else {
      outer.animateTo(
        0,
        duration: ExpandHeaderOnTabChange.duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onTab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
