import 'package:flutter/widgets.dart';

/// Isi tab yang tetap hidup setelah tab lain dibuka: data dan filternya
/// tidak hilang, dan tidak dimuat ulang saat kembali.
class KeepAliveTab extends StatefulWidget {
  const KeepAliveTab({super.key, required this.child});
  final Widget child;

  @override
  State<KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
