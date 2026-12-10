import 'dart:async';

import 'package:flutter/material.dart';

/// Label kecil "Diperbarui 10:30 WIB" / "Bursa tutup · …" / "Menyambung ulang…" / "Data terakhir …".
/// [offline] memberi ikon putus di depannya.
///
/// Dihitung ulang tiap menit walau tidak ada pesan baru, supaya label berganti saat sesi bursa
/// tutup atau hari berganti. [compute] menerima jam sekarang (UTC); null -> tidak tampil.
class FreshnessLabel extends StatefulWidget {
  const FreshnessLabel({super.key, required this.compute, this.offline = false});

  final String? Function(DateTime nowUtc) compute;
  final bool offline;

  @override
  State<FreshnessLabel> createState() => _FreshnessLabelState();
}

class _FreshnessLabelState extends State<FreshnessLabel> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String? text = widget.compute(DateTime.now().toUtc());
    if (text == null) return const SizedBox.shrink();
    final Color color = Theme.of(context).colorScheme.onSurfaceVariant;
    final TextStyle? style =
        Theme.of(context).textTheme.bodySmall?.copyWith(color: color, fontSize: 11);
    final Widget label = Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
    if (!widget.offline) return label;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(Icons.sync_problem, size: 12, color: color),
        const SizedBox(width: 4),
        Flexible(child: label),
      ],
    );
  }
}
