import 'dart:async';

import 'package:cuan_app/components/chart_detail_box.dart';
import 'package:cuan_app/data/model/foreign_flow.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/utils/foreign_flow_view.dart';
import 'package:cuan_app/utils/number_format.dart';
import 'package:cuan_app/utils/rupiah_compact.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

/// Grafik Net Foreign Flow (desain 11), dua bentuk seperti Stockbit; harga selalu di sumbu kanan:
/// - batang net asing per hari bursa (hijau net beli, merah net jual) dan garis harga penutupan;
/// - [showCandles]: candle harga dan garis Foreign Flow (jumlah berjalan net sejak awal rentang).
///
/// Sumbu X memakai kategori tanggal, jadi akhir pekan tidak meninggalkan celah.
class ForeignFlowChart extends StatefulWidget {
  const ForeignFlowChart({super.key, required this.points, this.showCandles = false});

  /// Titik rentang terpilih, urut tanggal menaik.
  final List<ForeignFlowPoint> points;
  final bool showCandles;

  @override
  State<ForeignFlowChart> createState() => _ForeignFlowChartState();
}

class _ForeignFlowChartState extends State<ForeignFlowChart> {
  /// Lama garis dan rinciannya bertahan sesudah jari diangkat, sama dengan grafik IHSG.
  static const Duration _detailFor = Duration(seconds: 3);

  /// Garis tegak dan rincian satu hari: 1x ketuk, geser kanan-kiri, atau tahan lalu geser (seperti
  /// Stockbit). Datanya sudah ada di app, jadi tidak memakai hit Invezgo.
  ///
  /// Bukan [ActivationMode.singleTap]: mode itu ikut muncul tiap kali halaman digulir di atas grafik.
  late final TrackballBehavior _tracker = TrackballBehavior(
    enable: true,
    activationMode: ActivationMode.longPress,
    shouldAlwaysShow: true, // hilangnya lewat [_hideTimer]
    lineDashArray: const <double>[4, 4],
    lineColor: Colors.grey,
    // Satu kotak di atas grafik, supaya tidak naik-turun mengikuti tinggi batang saat digeser.
    tooltipDisplayMode: TrackballDisplayMode.groupAllPoints,
    tooltipAlignment: ChartAlignment.near,
    builder: (BuildContext context, TrackballDetails details) {
      final int? index = details.groupingModeInfo?.currentPointIndices.firstOrNull;
      if (index == null || index >= widget.points.length) return const SizedBox.shrink();
      return _PointDetail(widget.points[index], showCandles: widget.showCandles);
    },
  );
  Timer? _hideTimer;
  Offset _touchedAt = Offset.zero;

  /// Arah geseran jari: true ke samping, false menggulir halaman. Null selama masih bisa jadi ketukan.
  bool? _sideways;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  /// [touch] = posisi jari di layar. Syncfusion menghitung dari bidang grafiknya, yaitu tanpa lebar
  /// sumbu kiri, jadi posisi di dalam widget ini tidak bisa langsung dipakai.
  void _show(Offset touch) {
    final RenderBox? area = _tracker.parentBox;
    if (area == null) return;
    final Offset at = area.globalToLocal(touch);
    _tracker.show(at.dx, at.dy, 'pixel');
  }

  void _hide() {
    _hideTimer?.cancel();
    _tracker.hide();
  }

  void _onPointerDown(PointerDownEvent event) {
    _hideTimer?.cancel();
    _touchedAt = event.position;
    _sideways = null;
  }

  void _onPointerMove(PointerMoveEvent event) {
    final Offset moved = event.position - _touchedAt;
    if (moved.distance >= kTouchSlop) _sideways ??= moved.dx.abs() > moved.dy.abs();
    if (_sideways ?? false) _show(event.position);
  }

  void _onPointerUp(PointerUpEvent event) {
    if (_sideways == null) _show(event.position);
    _hideTimer?.cancel();
    _hideTimer = Timer(_detailFor, _hide);
  }

  @override
  Widget build(BuildContext context) {
    final List<ForeignFlowPoint> points = widget.points;
    final ColorScheme cs = Theme.of(context).colorScheme;
    final MarketColors market = MarketColors.of(context);
    final double animationMs = MediaQuery.disableAnimationsOf(context) ? 0 : 500;
    final Color grid = cs.outline.withValues(alpha: .15);
    final Color priceColor = cs.onSurface.withValues(alpha: .8);
    final TextStyle axisStyle = TextStyle(fontSize: 10, color: cs.onSurfaceVariant);
    final Color flowColor = _flowColor(context);
    final ForeignFlowScale netScale = foreignFlowNetScale(points, flow: widget.showCandles);
    // Null = saham tanpa candle harian di DB: garis harga tidak tergambar, sumbunya disembunyikan.
    final ForeignFlowScale? priceScale = foreignFlowPriceScale(points);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 220,
          child: Listener(
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerUp,
            onPointerCancel: (_) => _hide(),
            child: GestureDetector(
              // Supaya halaman tidak ikut tergulir selagi jari menggeser ke samping. Garisnya digeser
              // oleh Listener: geseran cepat direbut pengenal pinch milik Syncfusion.
              onHorizontalDragStart: (_) {},
              child: SfCartesianChart(
                plotAreaBorderWidth: 0,
                trackballBehavior: _tracker,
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
                // Grafik yang trackball-nya aktif harus punya nilai di tiap titik: rinciannya dicari dari
                // nomor titiknya.
                series: <CartesianSeries<ForeignFlowPoint, DateTime>>[
                  if (widget.showCandles) ...<CartesianSeries<ForeignFlowPoint, DateTime>>[
                    CandleSeries<ForeignFlowPoint, DateTime>(
                      name: 'candle',
                      enableTrackball: false,
                      dataSource: points,
                      xValueMapper: (ForeignFlowPoint p, _) => p.date,
                      openValueMapper: (ForeignFlowPoint p, _) => p.candle?.open,
                      highValueMapper: (ForeignFlowPoint p, _) => p.candle?.high,
                      lowValueMapper: (ForeignFlowPoint p, _) => p.candle?.low,
                      closeValueMapper: (ForeignFlowPoint p, _) => p.candle?.close,
                      // Bukan bullColor/bearColor: di sana harga yang tetap ikut merah.
                      pointColorMapper: (ForeignFlowPoint p, _) => switch (p.candle) {
                        final ForeignFlowCandle c => c.close >= c.open ? market.up : market.down,
                        null => null,
                      },
                      enableSolidCandles: true,
                      yAxisName: 'price',
                      animationDuration: animationMs,
                    ),
                    LineSeries<ForeignFlowPoint, DateTime>(
                      name: 'flow',
                      dataSource: points,
                      xValueMapper: (ForeignFlowPoint p, _) => p.date,
                      yValueMapper: (ForeignFlowPoint p, _) => p.flow,
                      color: flowColor,
                      width: 2,
                      animationDuration: animationMs,
                    ),
                  ] else ...<CartesianSeries<ForeignFlowPoint, DateTime>>[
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
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 4,
          children: <Widget>[
            if (widget.showCandles) ...<Widget>[
              _Legend(label: 'Harga', color: priceColor, icon: Icons.candlestick_chart_rounded),
              _Legend(label: 'Foreign Flow', color: flowColor, line: true),
            ] else ...<Widget>[
              _Legend(label: 'Harga', color: priceColor, line: true),
              _Legend(label: 'Net F Buy', color: market.up),
              _Legend(label: 'Net F Sell', color: market.down),
            ],
          ],
        ),
      ],
    );
  }
}

/// Rupiah ringkas tanpa "Rp", supaya sumbu dan rinciannya sempit ("600 B", "-1.2 T").
String _money(num value, {int decimals = 1}) =>
    formatRupiahCompact(value, decimals: decimals).replaceFirst('Rp ', '');

/// Warna garis Foreign Flow: jingga seperti Stockbit, supaya tidak tertukar dengan candle.
Color _flowColor(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFF9F5A)
    : const Color(0xFFD9480F);

/// Rincian satu hari saat grafik diketuk atau digeser: tanggal, harga penutupan, dan net asing (atau Foreign Flow).
class _PointDetail extends StatelessWidget {
  const _PointDetail(this.point, {required this.showCandles});

  final ForeignFlowPoint point;
  final bool showCandles;

  @override
  Widget build(BuildContext context) {
    final MarketColors market = MarketColors.of(context);
    final bool buy = point.net >= 0;
    return ChartDetailBox(
      title: DateFormat('dd MMM yy').format(point.date),
      rows: <ChartDetailRow>[
        if (point.candle?.close ?? point.close case final double close)
          (
            label: 'Harga',
            value: formatPriceFull(close),
            marker: Theme.of(context).colorScheme.onSurface.withValues(alpha: .8),
            valueColor: null,
          ),
        if (showCandles)
          (
            label: 'Foreign Flow',
            value: _money(point.flow, decimals: 2),
            marker: _flowColor(context),
            valueColor: null,
          )
        else
          (
            label: buy ? 'Net F Buy' : 'Net F Sell',
            value: _money(point.net, decimals: 2),
            marker: buy ? market.up : market.down,
            valueColor: null,
          ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.label, required this.color, this.line = false, this.icon});

  final String label;
  final Color color;

  /// true: penanda garis; false: kotak (batang).
  final bool line;

  /// Penanda lain, menggantikan garis atau kotak.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (icon != null)
          Icon(icon, size: 14, color: color)
        else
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
