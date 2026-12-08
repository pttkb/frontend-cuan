import 'package:flutter/material.dart';

/// Isi tab ke-[index] yang tetap hidup setelah tab lain dibuka: data dan
/// filternya tidak hilang, dan tidak dimuat ulang saat kembali.
///
/// Di dalam [NestedScrollView], hanya tab yang sedang aktif yang memakai
/// scroll controller bersama (PrimaryScrollController). Tab yang hidup di
/// belakang dilepas darinya. Kalau tidak, daftar tab lain yang posisinya di
/// paling atas ikut dihitung NestedScrollView, sehingga saat tab aktif
/// digulir ke atas dari tengah, header (harga + chart) langsung ikut turun
/// padahal isinya belum sampai atas.
class KeepAliveTab extends StatefulWidget {
  const KeepAliveTab({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  TabController? _tabs;

  @override
  bool get wantKeepAlive => true;

  bool get _active => _tabs == null || _tabs!.index == widget.index;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.maybeOf(context);
    if (tabs == _tabs) return;
    _tabs?.removeListener(_onTab);
    _tabs = tabs?..addListener(_onTab);
  }

  void _onTab() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onTab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final shared = PrimaryScrollController.maybeOf(context);
    // Selalu satu PrimaryScrollController (aktif: controller bersama; tidak
    // aktif: kosong, daftar memakai controller-nya sendiri) supaya tipe
    // widget sama dan isi tab tidak dibuat ulang saat berganti.
    return _active && shared != null
        ? PrimaryScrollController(controller: shared, child: widget.child)
        : PrimaryScrollController.none(child: widget.child);
  }
}
