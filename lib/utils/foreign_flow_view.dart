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

  const ForeignFlowPoint({required this.date, required this.net, required this.flow, this.close});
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
/// awal rentang.
List<ForeignFlowPoint> foreignFlowView(
  List<ForeignFlowRow> rows,
  ForeignFlowRange range,
  DateTime lastDay,
) {
  final DateTime start = foreignFlowRangeStart(range, lastDay);
  final List<ForeignFlowPoint> points = <ForeignFlowPoint>[];
  double flow = 0;
  for (final ForeignFlowRow row in rows) {
    if (row.date.isBefore(start) || row.date.isAfter(lastDay)) continue;
    flow += row.net;
    points.add(ForeignFlowPoint(date: row.date, net: row.net, flow: flow, close: row.close));
  }
  return points;
}
