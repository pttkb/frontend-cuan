import 'package:cuan_app/utils/live_bar.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:flutter_test/flutter_test.dart';

/// Waktu bar seperti yang diterima app: komponen jamnya = jam WIB (Invezgo memberi akhiran Z).
DateTime bar(int month, int day, [int hour = 0, int minute = 0]) =>
    DateTime.utc(2025, month, day, hour, minute);

/// Instan nyata dari jam WIB.
DateTime wib(int month, int day, int hour, int minute, [int second = 0]) =>
    DateTime.utc(2025, month, day, hour, minute, second)
        .subtract(const Duration(hours: 7));

bool fits(DateTime barStart, String interval, PriceStamp stamp) =>
    liveFitsLastBar(barStart: barStart, interval: interval, stamp: stamp);

void main() {
  final DateTime tue9 = DateTime.utc(2025, 12, 9);

  test('menit: as_of harus di dalam bar', () {
    expect(fits(bar(12, 9, 10, 29), '1m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 29, 40))), isTrue);
    expect(fits(bar(12, 9, 10, 29), '1m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 30, 5))), isFalse);
    expect(fits(bar(12, 9, 10, 15), '15m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 29, 59))), isTrue);
    expect(fits(bar(12, 9, 10, 29), '1m',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 28, 59))), isFalse);
    expect(fits(bar(12, 9, 10, 29), '1m', PriceStamp(date: tue9)), isFalse,
        reason: 'tanpa as_of tidak bisa dipastikan');
  });

  test('jam', () {
    expect(fits(bar(12, 9, 10), '1H',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 59))), isTrue);
    expect(fits(bar(12, 9, 10), '1h',
        PriceStamp(date: tue9, asOf: wib(12, 9, 11, 0))), isFalse);
    expect(fits(bar(12, 9, 9), '2h',
        PriceStamp(date: tue9, asOf: wib(12, 9, 10, 45))), isTrue);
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
