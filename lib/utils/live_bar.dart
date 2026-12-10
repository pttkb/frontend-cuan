import 'package:cuan_app/utils/price_freshness.dart';

/// Apakah harga live dengan cap [stamp] boleh menimpa bar terakhir chart yang mulai di [barStart].
///
/// Bar menit dan jam: [barStart] instan asli (backend mengirim `+07:00`); tanpa zona dianggap jam
/// WIB. Bar harian ke atas: hanya tanggal [barStart] yang dibaca, apa adanya (tanggal WIB; dari
/// Invezgo berakhiran Z, dari DB tanpa zona). [interval] peka huruf: `m` menit, `h`/`H` jam,
/// `d`/`D` hari, `w`/`W` minggu, `M` bulan, `Y` tahun. Interval lain -> false (jangan tambal).
///
/// [candlesAsOf]: jam data chart diambil backend. Harga yang lebih tua dari itu -> false, karena
/// candle-nya sudah berisi harga yang lebih baru.
bool liveFitsLastBar({
  required DateTime barStart,
  required String interval,
  required PriceStamp stamp,
  DateTime? candlesAsOf,
}) {
  final Match? m = RegExp(r'^(\d+)([mhHdDwWMY])$').firstMatch(interval.trim());
  final DateTime? date = stamp.date;
  if (m == null || date == null) return false;
  final DateTime? asOf = stamp.asOf;
  if (asOf != null && candlesAsOf != null && asOf.isBefore(candlesAsOf)) return false;
  final int n = int.parse(m[1]!);
  final String unit = m[2]!;
  final DateTime startDay = DateTime.utc(barStart.year, barStart.month, barStart.day);

  switch (unit) {
    case 'm':
    case 'h':
    case 'H':
      if (asOf == null) return false;
      final DateTime start = barStart.isUtc ? barStart : _wibInstant(barStart);
      final Duration len = unit == 'm' ? Duration(minutes: n) : Duration(hours: n);
      return !asOf.isBefore(start) && asOf.isBefore(start.add(len));
    case 'd':
    case 'D':
      return !date.isBefore(startDay) && date.isBefore(startDay.add(Duration(days: n)));
    case 'w':
    case 'W':
      final DateTime week = _monday(startDay);
      return !date.isBefore(week) && date.isBefore(week.add(Duration(days: 7 * n)));
    case 'M':
      final DateTime from = DateTime.utc(startDay.year, startDay.month);
      return !date.isBefore(from) &&
          date.isBefore(DateTime.utc(startDay.year, startDay.month + n));
    case 'Y':
      return !date.isBefore(DateTime.utc(startDay.year)) &&
          date.isBefore(DateTime.utc(startDay.year + n));
  }
  return false;
}

DateTime _monday(DateTime day) => day.subtract(Duration(days: day.weekday - DateTime.monday));

/// Jam WIB tanpa zona -> instan UTC.
DateTime _wibInstant(DateTime t) =>
    DateTime.utc(t.year, t.month, t.day, t.hour, t.minute).subtract(const Duration(hours: 7));
