import 'package:flutter/widgets.dart';

/// Memuat ulang sendiri isi yang gagal dimuat begitu koneksi kembali.
///
/// [onRetry] dipanggil sekali tiap tersambung ([connected]) kalau muatan terakhir gagal ([failed]),
/// juga bila gagalnya baru ketahuan sesudah tersambung. Gagal lagi: menunggu sambungan berikutnya,
/// supaya server yang terus menolak tidak ditanya berulang-ulang.
class RetryOnReconnect extends StatefulWidget {
  const RetryOnReconnect({
    super.key,
    required this.connected,
    required this.failed,
    required this.onRetry,
    required this.child,
  });

  final bool connected;
  final bool failed;
  final VoidCallback onRetry;
  final Widget child;

  @override
  State<RetryOnReconnect> createState() => _RetryOnReconnectState();
}

class _RetryOnReconnectState extends State<RetryOnReconnect> {
  /// Sambungan yang sekarang belum dipakai untuk memuat ulang.
  bool _mayRetry = false;

  @override
  void initState() {
    super.initState();
    _mayRetry = widget.connected;
  }

  @override
  void didUpdateWidget(RetryOnReconnect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.connected != oldWidget.connected) _mayRetry = widget.connected;
    if (!_mayRetry || !widget.failed) return;
    _mayRetry = false;
    // Sesudah frame ini: memuat ulang mengubah state, yang tidak boleh terjadi selagi build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onRetry();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
