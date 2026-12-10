import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/chart_payload.dart';
import 'package:cuan_app/utils/live_bar.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:flutter_test/flutter_test.dart';

/// Waktu bar harian ke atas seperti yang diterima app: tanggalnya = tanggal WIB.
DateTime bar(int month, int day) => DateTime.utc(2025, month, day);

/// Instan nyata dari jam WIB. Bar menit/jam dari backend (`+07:00`) juga dibaca Dart sebagai ini.
DateTime wib(int month, int day, int hour, int minute, [int second = 0]) =>
    DateTime.utc(2025, month, day, hour, minute, second)
        .subtract(const Duration(hours: 7));

bool fits(DateTime barStart, String interval, PriceStamp stamp, {DateTime? candlesAsOf}) =>
    liveFitsLastBar(
      barStart: barStart,
      interval: interval,
      stamp: stamp,
      candlesAsOf: candlesAsOf,
    );

void main() {
  final DateTime tue9 = DateTime.utc(2025, 12, 9);

  test('menit: as_of harus di dalam bar', () {
    expect(fits(wib(12, 9, 10, 29), '1m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 29, 40))), isTrue);
    expect(fits(wib(12, 9, 10, 29), '1m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 30, 5))), isFalse);
    expect(fits(wib(12, 9, 10, 15), '15m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 29, 59))), isTrue);
    expect(fits(wib(12, 9, 10, 29), '1m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 28, 59))), isFalse);
    expect(fits(wib(12, 9, 10, 29), '1m', PriceStamp(date: tue9)), isFalse,
        reason: 'tanpa as_of tidak bisa dipastikan');
  });

  test('jam', () {
    expect(fits(wib(12, 9, 10, 0), '1H',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 59))), isTrue);
    expect(fits(wib(12, 9, 10, 0), '1h',
        PriceStamp(date: tue9, asOf: wib(12, 9, 11, 0))), isFalse);
    expect(fits(wib(12, 9, 9, 0), '2h',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 45))), isTrue);
  });

  test('bar menit seperti yang dikirim backend cocok dengan harga pada jam yang sama', () {
    final PriceStamp stamp = PriceStamp(date: tue9, asOf: wib(12, 9, 10, 18));
    // /stocks/{ticker}/candles
    final CandleItem candle = CandleItem.fromJson(<String, dynamic>{
      'ts': '2025-12-09T10:15:00+07:00', 'open': 1, 'high': 1, 'low': 1, 'close': 1, 'volume': 1,
    });
    expect(fits(candle.ts, '15m', stamp), isTrue);
    // /stocks/{ticker}/chart-with-indicators: detik unix
    final ChartPayload payload = ChartPayload.fromJson(<String, dynamic>{
      'candles': <Map<String, dynamic>>[
        <String, dynamic>{'time': wib(12, 9, 10, 15).millisecondsSinceEpoch ~/ 1000, 'close': 1},
      ],
    });
    expect(fits(payload.candles.last.time, '15m', stamp), isTrue);
    expect(fits(payload.candles.last.time, '1h', stamp), isTrue);
  });

  test('bar menit tanpa zona dibaca sebagai jam WIB', () {
    expect(fits(DateTime(2025, 12, 9, 10, 15), '15m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 18))), isTrue);
  });

  test('harga yang lebih tua dari data candle tidak dipakai', () {
    bool at(int minute, {DateTime? candlesAsOf}) => fits(
          wib(12, 9, 10, 15),
          '15m',
          PriceStamp(date: tue9, asOf: wib(12, 9, 10, minute)),
          candlesAsOf: candlesAsOf,
        );
    final DateTime loaded = wib(12, 9, 10, 20);
    expect(at(18, candlesAsOf: loaded), isFalse, reason: 'harga 10:18, candle ditarik 10:20');
    expect(at(20, candlesAsOf: loaded), isTrue);
    expect(at(25, candlesAsOf: loaded), isTrue);
    expect(at(18), isTrue, reason: 'jam candle tidak diketahui: aturan lama');
    expect(fits(bar(12, 9), '1D', PriceStamp(date: tue9), candlesAsOf: loaded), isTrue,
        reason: 'jam harga tidak diketahui: aturan lama');
  });

  test('hari: tanggal WIB sama', () {
    expect(fits(bar(12, 9), '1D', PriceStamp(date: tue9)), isTrue);
    expect(fits(bar(12, 9), '1d', PriceStamp(date: tue9, asOf: wib(12, 9, 10, 0))),
        isTrue);
    expect(fits(bar(12, 8), '1D', PriceStamp(date: tue9)), isFalse);
  });

  test('bar harian yang di-parse sebagai jam lokal (tanpa zona) tetap dibaca apa adanya', () {
    final DateTime local = DateTime(2025, 12, 9);
    expect(fits(local, '1d', PriceStamp(date: tue9)), isTrue);
  });

  test('minggu: Senin-Jumat yang sama', () {
    // Bar minggu dimulai Senin 8 Des; Jumat 12 Des masih minggu yang sama
    expect(fits(bar(12, 8), '1W', PriceStamp(date: DateTime.utc(2025, 12, 12))), isTrue);
    expect(fits(bar(12, 8), '1w', PriceStamp(date: DateTime.utc(2025, 12, 15))), isFalse);
    // Bar mulai hari bursa pertama (Selasa) tetap minggu yang sama dengan Kamis
    expect(fits(bar(12, 9), '1W', PriceStamp(date: DateTime.utc(2025, 12, 11))), isTrue);
  });

  test('bulan dan tahun', () {
    expect(fits(bar(12, 1), '1M', PriceStamp(date: tue9)), isTrue);
    expect(fits(bar(11, 3), '1M', PriceStamp(date: tue9)), isFalse);
    expect(fits(bar(10, 1), '3M', PriceStamp(date: tue9)), isTrue);
    expect(fits(bar(7, 1), '3M', PriceStamp(date: tue9)), isFalse);
    expect(fits(bar(7, 1), '6M', PriceStamp(date: tue9)), isTrue);
    expect(fits(bar(1, 2), '1Y', PriceStamp(date: tue9)), isTrue);
    expect(fits(DateTime.utc(2024, 1, 2), '1Y', PriceStamp(date: tue9)), isFalse);
  });

  test('interval tak dikenal atau cap tanpa tanggal -> false', () {
    expect(fits(bar(12, 9), 'YTD', PriceStamp(date: tue9)), isFalse);
    expect(fits(bar(12, 9), '1D', const PriceStamp()), isFalse);
  });
}
