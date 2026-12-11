import 'package:cuan_app/utils/price_freshness.dart';

/// Hari bursa dari "YYYY-MM-DD" -> DateTime(y, m, d) apa adanya.
///
/// Sengaja tanpa toLocal/toUtc: tanggal bursa bukan sebuah saat, jadi tidak boleh bergeser karena zona
/// waktu HP. Teks berakhiran `Z` pun dibaca angka tanggalnya saja.
DateTime _tradingDay(Object? value) {
  final DateTime d = DateTime.parse(value.toString());
  return DateTime(d.year, d.month, d.day);
}

double? _double(Object? value) => value is num ? value.toDouble() : null;

/// Net asing satu hari bursa (rupiah, pasar reguler) dan harga penutupan hari itu kalau ada.
class ForeignFlowRow {
  final DateTime date;
  final double net;
  final double? close;

  const ForeignFlowRow({required this.date, required this.net, this.close});

  factory ForeignFlowRow.fromJson(Map<String, dynamic> json) => ForeignFlowRow(
    date: _tradingDay(json['date']),
    net: (json['net'] as num).toDouble(),
    close: _double(json['close']),
  );
}

/// Harga satu hari bursa, rupiah per saham.
class ForeignFlowCandle {
  final DateTime date;
  final double open;
  final double high;
  final double low;
  final double close;

  const ForeignFlowCandle({
    required this.date,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });

  factory ForeignFlowCandle.fromJson(Map<String, dynamic> json) => ForeignFlowCandle(
    date: _tradingDay(json['date']),
    open: (json['open'] as num).toDouble(),
    high: (json['high'] as num).toDouble(),
    low: (json['low'] as num).toDouble(),
    close: (json['close'] as num).toDouble(),
  );
}

/// Seri net asing satu saham, urut tanggal menaik (jaminan backend).
class ForeignFlowSeries {
  final String ticker;

  /// Hari bursa terakhir yang angkanya sudah final (titik cek 19:00 WIB).
  final DateTime lastDay;

  /// Jam backend menarik seri ini dari Invezgo (UTC). Null kalau tidak bisa dipastikan.
  final DateTime? asOf;
  final List<ForeignFlowRow> rows;

  /// Candle harian sejak baris pertama, termasuk hari tanpa transaksi asing. Kosong kalau server belum
  /// mengirimnya.
  final List<ForeignFlowCandle> candles;

  const ForeignFlowSeries({
    required this.ticker,
    required this.lastDay,
    this.asOf,
    required this.rows,
    this.candles = const <ForeignFlowCandle>[],
  });

  factory ForeignFlowSeries.fromJson(Map<String, dynamic> json) => ForeignFlowSeries(
    ticker: json['ticker'] as String,
    lastDay: _tradingDay(json['last_day']),
    asOf: parseDataAsOf(json['as_of']),
    rows: <ForeignFlowRow>[
      for (final dynamic row in json['rows'] as List<dynamic>)
        ForeignFlowRow.fromJson(row as Map<String, dynamic>),
    ],
    candles: <ForeignFlowCandle>[
      for (final dynamic candle in json['candles'] as List<dynamic>? ?? const <dynamic>[])
        ForeignFlowCandle.fromJson(candle as Map<String, dynamic>),
    ],
  );
}

/// Beli dan jual satu hari bursa, dipisah asing dan domestik: nilai rupiah, atau volume dalam saham.
class ForeignFlowSplit {
  final double foreignBuy;
  final double foreignSell;
  final double domesticBuy;
  final double domesticSell;

  const ForeignFlowSplit({
    required this.foreignBuy,
    required this.foreignSell,
    required this.domesticBuy,
    required this.domesticSell,
  });

  double get foreign => foreignBuy + foreignSell;
  double get domestic => domesticBuy + domesticSell;
  double get total => foreign + domestic;

  /// [suffix] = akhiran nama kuncinya ('' untuk rupiah, '_volume' untuk saham). Null kalau salah satu
  /// angkanya tidak dikirim server.
  static ForeignFlowSplit? fromJson(Map<String, dynamic> json, String suffix) {
    final double? foreignBuy = _double(json['foreign_buy$suffix']);
    final double? foreignSell = _double(json['foreign_sell$suffix']);
    final double? domesticBuy = _double(json['domestic_buy$suffix']);
    final double? domesticSell = _double(json['domestic_sell$suffix']);
    if (foreignBuy == null || foreignSell == null || domesticBuy == null || domesticSell == null) {
      return null;
    }
    return ForeignFlowSplit(
      foreignBuy: foreignBuy,
      foreignSell: foreignSell,
      domesticBuy: domesticBuy,
      domesticSell: domesticSell,
    );
  }
}

/// Rincian asing satu hari bursa. Angka yang tidak ada datanya null, bukan nol.
class ForeignFlowDay {
  final DateTime date;
  final double? foreignBuy;
  final double? foreignSell;
  final double? net;
  final double? foreignPct;
  final double? domesticPct;
  final double? netLot;
  final int? netFreq;
  final double? avgBuy;
  final double? avgSell;

  /// Pembagian asing dan domestik dalam rupiah dan dalam saham.
  final ForeignFlowSplit? value;
  final ForeignFlowSplit? volume;

  const ForeignFlowDay({
    required this.date,
    this.foreignBuy,
    this.foreignSell,
    this.net,
    this.foreignPct,
    this.domesticPct,
    this.netLot,
    this.netFreq,
    this.avgBuy,
    this.avgSell,
    this.value,
    this.volume,
  });

  /// False = tanggal itu tidak punya rincian (mis. tidak ada transaksi asing).
  bool get hasDetail => foreignBuy != null && foreignSell != null;

  factory ForeignFlowDay.fromJson(Map<String, dynamic> json) => ForeignFlowDay(
    date: _tradingDay(json['date']),
    foreignBuy: _double(json['foreign_buy']),
    foreignSell: _double(json['foreign_sell']),
    net: _double(json['net']),
    foreignPct: _double(json['foreign_pct']),
    domesticPct: _double(json['domestic_pct']),
    netLot: _double(json['net_lot']),
    netFreq: (json['net_freq'] as num?)?.toInt(),
    avgBuy: _double(json['avg_buy']),
    avgSell: _double(json['avg_sell']),
    value: ForeignFlowSplit.fromJson(json, ''),
    volume: ForeignFlowSplit.fromJson(json, '_volume'),
  );
}
