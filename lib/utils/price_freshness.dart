import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/utils/idx_session.dart';
import 'package:cuan_app/utils/wib_time.dart';

/// Seberapa baru sebuah harga: tanggal candle terakhir dan jam backend terakhir mengambilnya
/// dari Invezgo (`date`/`as_of` di tick WebSocket).
class PriceStamp {
  const PriceStamp({this.date, this.asOf});

  /// Tanggal data menurut WIB, disimpan sebagai `DateTime.utc(y, m, d)`.
  final DateTime? date;

  /// Instan backend terakhir mengambil harga ini (null = tidak diketahui).
  final DateTime? asOf;

  /// Dari satu baris tick; null kalau tanggalnya tidak ada (backend lama).
  static PriceStamp? fromJson(Map<dynamic, dynamic> row, {String dateKey = 'date'}) {
    final DateTime? date = _parseDate(row[dateKey]);
    if (date == null) return null;
    final Object? asOf = row['as_of'];
    return PriceStamp(
      date: date,
      asOf: asOf is String ? DateTime.tryParse(asOf)?.toUtc() : null,
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String) return null;
    final Match? m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim());
    if (m == null) return null;
    return DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  @override
  bool operator ==(Object other) =>
      other is PriceStamp && other.date == date && other.asOf == asOf;

  @override
  int get hashCode => Object.hash(date, asOf);
}

/// Jam data dari header `X-Data-As-Of` (ISO dengan zona) -> UTC. Kosong, rusak, atau tanpa zona
/// (jamnya tidak bisa dipastikan) -> null.
DateTime? parseDataAsOf(Object? value) {
  if (value is! String) return null;
  final DateTime? at = DateTime.tryParse(value.trim());
  return at != null && at.isUtc ? at : null;
}

DateTime _wibDate(DateTime nowUtc) {
  final DateTime w = toWib(nowUtc);
  return DateTime.utc(w.year, w.month, w.day);
}

/// Teks label kesegaran (desain 09). Null = tidak tampil. Tidak pernah "Live".
///
/// [priceShown]: harga sudah tampil walau belum ada [stamp] (header detail saham memakai harga dari
/// daftar sampai harga live datang), jadi saat offline tetap diberi keterangan. Jam harga itu tidak
/// diketahui, jadi putus lama pun tetap "Menyambung ulang…".
String? freshnessLabel({
  required LiveStatus status,
  required PriceStamp? stamp,
  required DateTime nowUtc,
  bool priceShown = false,
}) {
  final DateTime? date = stamp?.date;
  if (stamp == null || date == null) {
    return priceShown && status.isOffline ? 'Menyambung ulang…' : null;
  }
  if (status == LiveStatus.offline) return 'Menyambung ulang…';
  final bool today = !date.isBefore(_wibDate(nowUtc));
  final DateTime? asOf = stamp.asOf;
  if (status == LiveStatus.stale) {
    if (!today) return 'Data terakhir ${formatHariTanggal(date)}';
    return asOf != null
        ? 'Data terakhir pukul ${formatWibClock(asOf)}'
        : 'Data terakhir hari ini';
  }
  if (!isIdxSessionActive(nowUtc)) {
    return 'Bursa tutup · data ${formatHariTanggal(date)}';
  }
  if (today) {
    return asOf != null ? 'Diperbarui ${formatWibClock(asOf)}' : 'Diperbarui hari ini';
  }
  return 'Belum ada data hari ini · data ${formatHariTanggal(date)}';
}

/// Satu cap untuk seluruh Watchlist: dari saham yang punya data hari ini saja, `as_of` paling
/// lama (tidak ada saham yang tampak lebih baru dari sebenarnya; saham disuspensi tidak menahan
/// label). Tidak ada data hari ini -> tanggal terbaru tanpa jam. Kosong -> null.
PriceStamp? watchlistStamp(Iterable<PriceStamp> stamps, DateTime nowUtc) {
  final DateTime today = _wibDate(nowUtc);
  DateTime? latest;
  bool hasToday = false;
  DateTime? oldestAsOf;
  for (final PriceStamp s in stamps) {
    final DateTime? date = s.date;
    if (date == null) continue;
    if (latest == null || date.isAfter(latest)) latest = date;
    if (date.isBefore(today)) continue;
    hasToday = true;
    final DateTime? asOf = s.asOf;
    if (asOf != null && (oldestAsOf == null || asOf.isBefore(oldestAsOf))) {
      oldestAsOf = asOf;
    }
  }
  if (latest == null) return null;
  return hasToday ? PriceStamp(date: today, asOf: oldestAsOf) : PriceStamp(date: latest);
}
