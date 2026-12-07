import 'package:cuan_app/components/skeleton.dart';
import 'package:flutter/material.dart';

/// Pengganti chart saat candle belum ada: loading, gagal (dengan tombol coba lagi),
/// atau memang kosong. Dipakai supaya app tidak menampilkan chart karangan.
class ChartStatusView extends StatelessWidget {
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;

  const ChartStatusView({
    super.key,
    required this.loading,
    this.error,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final muted = t.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant);

    final Widget child;
    if (loading) {
      return const ChartSkeleton();
    } else if (error != null) {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, color: cs.error),
          const SizedBox(height: 8),
          Text('Chart gagal dimuat', style: muted, textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 4),
            TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ],
      );
    } else {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.show_chart, color: cs.onSurfaceVariant),
          const SizedBox(height: 8),
          Text('Belum ada data chart', style: muted),
          if (onRetry != null) ...[
            const SizedBox(height: 4),
            TextButton(onPressed: onRetry, child: const Text('Muat ulang')),
          ],
        ],
      );
    }
    return Center(child: child);
  }
}
