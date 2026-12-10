import 'package:cuan_app/components/freshness_label.dart';
import 'package:cuan_app/controllers/chart_data_source.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:flutter/material.dart';

/// Judul chart layar penuh: simbolnya, dan di bawahnya seberapa baru harga live-nya. Diperkecil
/// kalau tidak muat di AppBar, supaya jamnya tidak terpotong.
class ChartTitle extends StatelessWidget {
  const ChartTitle({super.key, required this.source});

  final ChartDataSource<ChangeNotifier> source;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: source,
    builder: (BuildContext context, _) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(source.symbol),
          FreshnessLabel(
            offline: source.liveStatus.isOffline,
            compute: (DateTime now) => freshnessLabel(
              status: source.liveStatus,
              stamp: source.liveStamp,
              nowUtc: now,
            ),
          ),
        ],
      ),
    ),
  );
}
