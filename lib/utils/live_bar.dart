import 'package:cuan_app/utils/price_freshness.dart';
import 'package:cuan_app/utils/wib_time.dart';

/// Apakah harga live dengan cap [stamp] termasuk bar terakhir chart yang mulai di [barStart].
///
/// [barStart] dibaca apa adanya: komponen jamnya adalah jam WIB (candle Invezgo memakai jam WIB
/// berakhiran Z; candle harian dari DB tanpa zona). [interval] peka huruf: `m` menit, `h`/`H` jam,
/// `d`/`D` hari, `w`/`W` minggu, `M` bulan, `Y` tahun. Interval lain -> false (jangan tambal).
bool liveFitsLastBar({
  required DateTime barStart,
  required String interval,
  required PriceStamp stamp,
}) {
  final Match? m = RegExp(r'^(\d+)([mhHdDwWMY])$').firstMatch(interval.trim());
  final DateTime? date = stamp.date;
  if (m == null || date == null) return false;
  final int n = int.parse(m[1]!);
  final String unit = m[2]!;
  final DateTime start = DateTime.utc(
    barStart.year,
    barStart.month,
    barStart.day,
    barStart.hour,
    barStart.minute,
  );
  final DateTime startDay = DateTime.utc(start.year, start.month, start.day);

  switch (unit) {
    case 'm':
    case 'h':
    case 'H':
      final DateTime? asOf = stamp.asOf;
      if (asOf == null) return false;
      final DateTime at = toWib(asOf);
      final Duration len = unit == 'm' ? Duration(minutes: n) : Duration(hours: n);
      return !at.isBefore(start) && at.isBefore(start.add(len));
    case 'd':
    case 'D':
      return !date.isBefore(startDay) && date.isBefore(startDay.add(Duration(days: n)));
    case 'w':
    case 'W':
      final DateTime week = _monday(startDay);
      return !date.isBefore(week) && date.isBefore(week.add(Duration(days: 7 * n)));
    case 'M':
      final DateTime from = DateTime.utc(start.year, start.month);
      return !date.isBefore(from) && date.isBefore(DateTime.utc(start.year, start.month + n));
    case 'Y':
      return !date.isBefore(DateTime.utc(start.year)) &&
          date.isBefore(DateTime.utc(start.year + n));
  }
  return false;
}

DateTime _monday(DateTime day) => day.subtract(Duration(days: day.weekday - DateTime.monday));
