import 'dart:math' as math;

import 'package:cuan_app/data/model/foreign_flow.dart';

/// Pilihan rentang di halaman Foreign Flow.
enum ForeignFlowRange {
  w1('1W'),
  m1('1M'),
  m3('3M'),
  ytd('YTD'),
  y1('1Y');

  const ForeignFlowRange(this.label);

  final String label;
}

/// Satu hari bursa di dalam rentang: net hari itu dan F Flow (jumlah berjalan net sejak awal rentang).
class ForeignFlowPoint {
  final DateTime date;
  final double net;
  final double flow;
  final double? close;
  final ForeignFlowCandle? candle;

  const ForeignFlowPoint({
    required this.date,
    required this.net,
    required this.flow,
    this.close,
    this.candle,
  });
}

/// Tanggal yang sama [months] bulan sebelumnya. Kalau tanggal itu tidak ada di bulan tujuan
/// (31 Maret - 1 bulan), dipakai hari terakhir bulan tujuan.
DateTime _monthsBack(DateTime day, int months) {
  final DateTime month = DateTime(day.year, day.month - months);
  final int lastOfMonth = DateTime(month.year, month.month + 1, 0).day;
  return DateTime(month.year, month.month, day.day < lastOfMonth ? day.day : lastOfMonth);
}

/// Hari pertama rentang (ikut dihitung), dihitung mundur dari hari bursa terakhir.
DateTime foreignFlowRangeStart(ForeignFlowRange range, DateTime lastDay) => switch (range) {
  // Lewat konstruktor, bukan Duration: selisih 7 x 24 jam bisa meleset di zona yang punya jam musim panas.
  ForeignFlowRange.w1 => DateTime(lastDay.year, lastDay.month, lastDay.day - 7),
  ForeignFlowRange.m1 => _monthsBack(lastDay, 1),
  ForeignFlowRange.m3 => _monthsBack(lastDay, 3),
  ForeignFlowRange.ytd => DateTime(lastDay.year),
  ForeignFlowRange.y1 => _monthsBack(lastDay, 12),
};

/// Baris [rows] (urut tanggal menaik) yang masuk rentang, dengan F Flow yang mulai lagi dari nol di
/// awal rentang. Kalau [candles] diisi, hari tanpa transaksi asing yang punya candle ikut masuk.
List<ForeignFlowPoint> foreignFlowView(
  List<ForeignFlowRow> rows,
  ForeignFlowRange range,
  DateTime lastDay, {
  List<ForeignFlowCandle> candles = const <ForeignFlowCandle>[],
}) {
  final DateTime start = foreignFlowRangeStart(range, lastDay);
  final List<ForeignFlowPoint> points = <ForeignFlowPoint>[];
  final Map<DateTime, ForeignFlowRow> rowOf = <DateTime, ForeignFlowRow>{
    for (final ForeignFlowRow row in rows) row.date: row,
  };
  final Map<DateTime, ForeignFlowCandle> candleOf = <DateTime, ForeignFlowCandle>{
    for (final ForeignFlowCandle candle in candles) candle.date: candle,
  };
  double flow = 0;
  for (final DateTime day in <DateTime>{...rowOf.keys, ...candleOf.keys}.toList()..sort()) {
    if (day.isBefore(start) || day.isAfter(lastDay)) continue;
    final double net = rowOf[day]?.net ?? 0;
    flow += net;
    points.add(
      ForeignFlowPoint(date: day, net: net, flow: flow, close: rowOf[day]?.close, candle: candleOf[day]),
    );
  }
  return points;
}

/// Batas sumbu grafik dengan lima label berjarak sama: di [min], di [max], dan tiga di antaranya.
typedef ForeignFlowScale = ({double min, double max, double interval});

ForeignFlowScale _scale(double low, double high) {
  final double step = (high - low) / 4;
  // Dijumlah bertahap seperti Syncfusion menaruh label: memakai [high] langsung bisa membuat label
  // teratas hilang karena selisih pembulatan.
  return (min: low, max: low + step + step + step + step, interval: step);
}

/// Sumbu harga: harga terendah sampai tertinggi di [points], ditambah 10% di tiap ujung (sama dengan
/// Stockbit). Mulai dari nol membuat garisnya hampir rata. Null kalau tidak ada harga sama sekali.
ForeignFlowScale? foreignFlowPriceScale(List<ForeignFlowPoint> points) {
  final List<double> prices = <double>[
    for (final ForeignFlowPoint p in points) ...<double>[?p.close, ?p.candle?.low, ?p.candle?.high],
  ];
  if (prices.isEmpty) return null;
  double low = prices.reduce(math.min);
  double high = prices.reduce(math.max);
  // Jarak antarlabel paling sedikit Rp1, supaya label yang dibulatkan tidak kembar.
  final double pad = math.max((high - low) * .1, (4 - (high - low)) / 2);
  low -= pad;
  high += pad;
  final double below = math.max(0, -low); // harga tidak pernah di bawah nol
  return _scale(low + below, high + below);
}

/// Sumbu net (atau F Flow, kalau [flow]): nol tepat di tengah, batasnya nilai terbesar ditambah 10%
/// (sama dengan Stockbit).
ForeignFlowScale foreignFlowNetScale(List<ForeignFlowPoint> points, {bool flow = false}) {
  double peak = 0;
  for (final ForeignFlowPoint p in points) {
    peak = math.max(peak, (flow ? p.flow : p.net).abs());
  }
  final double bound = peak == 0 ? 4 : peak * 1.1;
  return _scale(-bound, bound);
}
