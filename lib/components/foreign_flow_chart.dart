import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/utils/foreign_flow_view.dart';
import 'package:cuan_app/utils/number_format.dart';
import 'package:cuan_app/utils/rupiah_compact.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

/// Grafik Net Foreign Flow (desain 11): batang net asing per hari bursa, hijau untuk net beli dan
/// merah untuk net jual, ditambah garis harga penutupan di sumbu kanan.
///
/// Sumbu X memakai kategori tanggal, jadi akhir pekan tidak meninggalkan celah.
class ForeignFlowChart extends StatefulWidget {
  const ForeignFlowChart({super.key, required this.points});

  /// Titik rentang terpilih, urut tanggal menaik.
  final List<ForeignFlowPoint> points;

  @override
  State<ForeignFlowChart> createState() => _ForeignFlowChartState();
}

class _ForeignFlowChartState extends State<ForeignFlowChart> {
  /// Tahan grafik: garis tegak dan rincian hari itu, ikut digeser, hilang saat dilepas (seperti
  /// Stockbit). Datanya sudah ada di app, jadi tidak memakai hit Invezgo.
  late final TrackballBehavior _hold = TrackballBehavior(
    enable: true,
    activationMode: ActivationMode.longPress,
    lineDashArray: const <double>[4, 4],
    lineColor: Colors.grey,
    // Satu kotak di atas grafik, supaya tidak naik-turun mengikuti tinggi batang saat digeser.
    tooltipDisplayMode: TrackballDisplayMode.groupAllPoints,
    tooltipAlignment: ChartAlignment.near,
    builder: (BuildContext context, TrackballDetails details) {
      final int? index = details.groupingModeInfo?.currentPointIndices.firstOrNull;
      if (index == null || index >= widget.points.length) return const SizedBox.shrink();
      return _PointDetail(widget.points[index]);
    },
  );


  @override
  Widget build(BuildContext context) {
    final List<ForeignFlowPoint> points = widget.points;
    final ColorScheme cs = Theme.of(context).colorScheme;
    final MarketColors market = MarketColors.of(context);
    final double animationMs = MediaQuery.disableAnimationsOf(context) ? 0 : 500;
    final Color grid = cs.outline.withValues(alpha: .15);
    final Color priceColor = cs.onSurface.withValues(alpha: .8);
    final TextStyle axisStyle = TextStyle(fontSize: 10, color: cs.onSurfaceVariant);
    final ForeignFlowScale netScale = foreignFlowNetScale(points);
    // Null = saham tanpa candle harian di DB: garis harga tidak tergambar, sumbunya disembunyikan.
    final ForeignFlowScale? priceScale = foreignFlowPriceScale(points);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 220,
          child: SfCartesianChart(
            plotAreaBorderWidth: 0,
            trackballBehavior: _hold,
            backgroundColor: Colors.transparent,
            margin: EdgeInsets.zero,
            primaryXAxis: DateTimeCategoryAxis(
              majorGridLines: const MajorGridLines(width: 0),
              majorTickLines: const MajorTickLines(width: 0),
              axisLine: AxisLine(width: 1, color: grid),
              dateFormat: DateFormat('dd MMM'),
              labelStyle: axisStyle,
            ),
            primaryYAxis: NumericAxis(
              minimum: netScale.min,
              maximum: netScale.max,
              interval: netScale.interval,
              axisLine: const AxisLine(width: 0),
              majorTickLines: const MajorTickLines(width: 0),
              majorGridLines: MajorGridLines(color: grid, width: 1),
              labelStyle: axisStyle,
              axisLabelFormatter: (AxisLabelRenderDetails details) =>
                  ChartAxisLabel(_money(details.value), axisStyle),
            ),
            axes: <ChartAxis>[
              NumericAxis(
                name: 'price',
                opposedPosition: true,
                isVisible: priceScale != null,
                minimum: priceScale?.min,
                maximum: priceScale?.max,
                interval: priceScale?.interval,
                axisLine: const AxisLine(width: 0),
                majorTickLines: const MajorTickLines(width: 0),
                majorGridLines: const MajorGridLines(width: 0),
                labelStyle: axisStyle,
                numberFormat: NumberFormat('#,##0'),
              ),
            ],
            series: <CartesianSeries<ForeignFlowPoint, DateTime>>[
              ColumnSeries<ForeignFlowPoint, DateTime>(
                name: 'net',
                dataSource: points,
                xValueMapper: (ForeignFlowPoint p, _) => p.date,
                yValueMapper: (ForeignFlowPoint p, _) => p.net,
                pointColorMapper: (ForeignFlowPoint p, _) => p.net >= 0 ? market.up : market.down,
                width: 0.7,
                animationDuration: animationMs,
              ),
              LineSeries<ForeignFlowPoint, DateTime>(
                name: 'price',
                enableTrackball: false, // rinciannya sudah memuat harga
                dataSource: points,
                xValueMapper: (ForeignFlowPoint p, _) => p.date,
                // Hari tanpa harga penutupan: garisnya terputus di titik itu.
                yValueMapper: (ForeignFlowPoint p, _) => p.close,
                emptyPointSettings: const EmptyPointSettings(mode: EmptyPointMode.gap),
                yAxisName: 'price',
                color: priceColor,
                width: 1.5,
                animationDuration: animationMs,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 4,
          children: <Widget>[
            _Legend(label: 'Harga', color: priceColor, line: true),
            _Legend(label: 'Net F Buy', color: market.up),
            _Legend(label: 'Net F Sell', color: market.down),
          ],
        ),
      ],
    );
  }
}

/// Rupiah ringkas tanpa "Rp", supaya sumbu dan rinciannya sempit ("600 B", "-1.2 T").
String _money(num value, {int decimals = 1}) =>
    formatRupiahCompact(value, decimals: decimals).replaceFirst('Rp ', '');

/// Kotak rincian satu hari saat grafik ditahan: tanggal, harga penutupan, dan net asing.
class _PointDetail extends StatelessWidget {
  const _PointDetail(this.point);

  final ForeignFlowPoint point;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final MarketColors market = MarketColors.of(context);
    final bool buy = point.net >= 0;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: .95),
        border: Border.all(color: cs.outline.withValues(alpha: .3)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: <Widget>[
            Text(
              DateFormat('dd MMM yy').format(point.date),
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (point.close case final double close)
              _row(theme, 'Harga', cs.onSurface.withValues(alpha: .8), formatPriceFull(close)),
            _row(
              theme,
              buy ? 'Net F Buy' : 'Net F Sell',
              buy ? market.up : market.down,
              _money(point.net, decimals: 2),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(ThemeData theme, String label, Color color, String value) => Row(
    children: <Widget>[
      _Legend(label: label, color: color),
      const SizedBox(width: 16),
      const Spacer(),
      Text(value, style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
    ],
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.label, required this.color, this.line = false});

  final String label;
  final Color color;

  /// true: penanda garis (harga); false: kotak (batang).
  final bool line;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: line ? 14 : 10,
          height: line ? 2 : 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
