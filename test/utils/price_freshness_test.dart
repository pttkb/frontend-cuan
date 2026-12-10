import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:flutter_test/flutter_test.dart';

/// Jam WIB -> instan UTC.
DateTime wib(int day, int hour, int minute) =>
    DateTime.utc(2025, 12, day, hour, minute).subtract(const Duration(hours: 7));

final DateTime fri5 = DateTime.utc(2025, 12, 5);
final DateTime mon8 = DateTime.utc(2025, 12, 8);
final DateTime tue9 = DateTime.utc(2025, 12, 9);

String? label(PriceStamp? stamp, DateTime now,
        {LiveStatus status = LiveStatus.connected}) =>
    freshnessLabel(status: status, stamp: stamp, nowUtc: now);

void main() {
  test('tanggal uji: Jumat 5, Senin 8, Selasa 9 Des 2025', () {
    expect(<int>[fri5.weekday, mon8.weekday, tue9.weekday],
        <int>[DateTime.friday, DateTime.monday, DateTime.tuesday]);
  });

  group('freshnessLabel', () {
    test('belum pernah ada data -> tidak tampil (juga saat offline)', () {
      expect(label(null, wib(9, 10, 45)), isNull);
      expect(label(null, wib(9, 10, 45), status: LiveStatus.offline), isNull);
    });

    test('harga tampil tanpa cap (header detail saham): keterangan hanya saat offline', () {
      String? header(LiveStatus status, {PriceStamp? stamp}) => freshnessLabel(
        status: status,
        stamp: stamp,
        nowUtc: wib(9, 10, 45),
        priceShown: true,
      );
      expect(header(LiveStatus.offline), 'Menyambung ulang…');
      expect(header(LiveStatus.connecting), isNull);
      expect(header(LiveStatus.connected), isNull);
      expect(header(LiveStatus.connected, stamp: PriceStamp(date: tue9, asOf: wib(9, 10, 30))),
          'Diperbarui 10:30 WIB');
    });

    test('offline mengalahkan baris lain', () {
      final PriceStamp stamp = PriceStamp(date: tue9, asOf: wib(9, 10, 30));
      expect(label(stamp, wib(9, 10, 45), status: LiveStatus.offline),
          'Menyambung ulang…');
      expect(label(stamp, wib(13, 10, 0), status: LiveStatus.offline),
          'Menyambung ulang…');
    });

    test('putus lama: jam data terakhir, atau tanggalnya kalau bukan data hari ini', () {
      String? stale(PriceStamp? stamp, DateTime now) =>
          label(stamp, now, status: LiveStatus.stale);
      expect(stale(PriceStamp(date: tue9, asOf: wib(9, 10, 30)), wib(9, 10, 45)),
          'Data terakhir pukul 10:30 WIB');
      expect(stale(PriceStamp(date: tue9), wib(9, 10, 45)), 'Data terakhir hari ini');
      expect(stale(PriceStamp(date: mon8, asOf: wib(8, 16, 10)), wib(9, 9, 5)),
          'Data terakhir Sen, 8 Des');
      expect(stale(null, wib(9, 10, 45)), isNull);
    });

    test('putus lama di luar jam bursa: jam sampai 23:59 WIB, sesudahnya tanggal', () {
      final PriceStamp close = PriceStamp(date: tue9, asOf: wib(9, 17, 5));
      String? stale(DateTime now) => label(close, now, status: LiveStatus.stale);
      expect(stale(wib(9, 23, 59)), 'Data terakhir pukul 17:05 WIB');
      expect(stale(wib(10, 0, 0)), 'Data terakhir Sel, 9 Des');
    });

    test('putus lama tanpa jam data (header detail saham): tetap menyambung ulang', () {
      String? header(PriceStamp? stamp) => freshnessLabel(
        status: LiveStatus.stale,
        stamp: stamp,
        nowUtc: wib(9, 10, 45),
        priceShown: true,
      );
      expect(header(null), 'Menyambung ulang…');
      expect(header(PriceStamp(date: tue9, asOf: wib(9, 10, 30))),
          'Data terakhir pukul 10:30 WIB');
    });

    test('status selain offline tidak mengubah teks', () {
      final PriceStamp stamp = PriceStamp(date: tue9, asOf: wib(9, 10, 30));
      for (final LiveStatus s in <LiveStatus>[
        LiveStatus.connecting,
        LiveStatus.retrying,
        LiveStatus.connected,
      ]) {
        expect(label(stamp, wib(9, 10, 45), status: s), 'Diperbarui 10:30 WIB');
      }
    });

    test('sesi tidak aktif -> Bursa tutup · data <hari, tanggal>', () {
      final PriceStamp friday = PriceStamp(date: fri5, asOf: wib(5, 16, 14));
      expect(label(friday, wib(6, 10, 0)), 'Bursa tutup · data Jum, 5 Des');
      expect(label(PriceStamp(date: tue9, asOf: wib(9, 16, 10)), wib(9, 17, 0)),
          'Bursa tutup · data Sel, 9 Des');
    });

    test('sesi aktif, data hari ini', () {
      expect(label(PriceStamp(date: tue9, asOf: wib(9, 10, 30)), wib(9, 10, 45)),
          'Diperbarui 10:30 WIB');
      expect(label(PriceStamp(date: tue9), wib(9, 10, 45)), 'Diperbarui hari ini');
    });

    test('sesi aktif, data sebelum hari ini', () {
      expect(label(PriceStamp(date: mon8, asOf: wib(8, 16, 10)), wib(9, 9, 5)),
          'Belum ada data hari ini · data Sen, 8 Des');
    });

    test('batas sesi 08:45 dan 16:30 WIB', () {
      final PriceStamp monday = PriceStamp(date: mon8);
      expect(label(monday, wib(9, 8, 44)), 'Bursa tutup · data Sen, 8 Des');
      expect(label(monday, wib(9, 8, 45)), 'Belum ada data hari ini · data Sen, 8 Des');
      final PriceStamp today = PriceStamp(date: tue9, asOf: wib(9, 16, 15));
      expect(label(today, wib(9, 16, 29)), 'Diperbarui 16:15 WIB');
      expect(label(today, wib(9, 16, 30)), 'Bursa tutup · data Sel, 9 Des');
    });
  });

  group('watchlistStamp', () {
    test('ambil as_of paling lama dari saham yang punya data hari ini', () {
      final PriceStamp? s = watchlistStamp(<PriceStamp>[
        PriceStamp(date: tue9, asOf: wib(9, 10, 30)),
        PriceStamp(date: tue9, asOf: wib(9, 10, 15)),
        PriceStamp(date: tue9),
        PriceStamp(date: mon8, asOf: wib(8, 9, 0)), // disuspensi: tidak menahan label
      ], wib(9, 10, 45));
      expect(s?.date, tue9);
      expect(s?.asOf, wib(9, 10, 15));
      expect(label(s, wib(9, 10, 45)), 'Diperbarui 10:15 WIB');
    });

    test('tidak ada data hari ini -> tanggal terbaru tanpa jam', () {
      final PriceStamp? s = watchlistStamp(<PriceStamp>[
        PriceStamp(date: fri5, asOf: wib(5, 16, 0)),
        PriceStamp(date: mon8, asOf: wib(8, 16, 0)),
      ], wib(9, 9, 5));
      expect(s?.date, mon8);
      expect(s?.asOf, isNull);
      expect(label(s, wib(9, 9, 5)), 'Belum ada data hari ini · data Sen, 8 Des');
    });

    test('kosong -> null; semua as_of kosong -> Diperbarui hari ini', () {
      expect(watchlistStamp(<PriceStamp>[], wib(9, 10, 0)), isNull);
      final PriceStamp? s = watchlistStamp(
          <PriceStamp>[PriceStamp(date: tue9), PriceStamp(date: tue9)],
          wib(9, 10, 0));
      expect(label(s, wib(9, 10, 0)), 'Diperbarui hari ini');
    });

    test('hari berganti menurut WIB, bukan UTC (23:59 -> 00:00)', () {
      final List<PriceStamp> stamps = <PriceStamp>[
        PriceStamp(date: tue9, asOf: wib(9, 16, 10)),
      ];
      expect(watchlistStamp(stamps, wib(9, 23, 59))?.asOf, wib(9, 16, 10));
      // 00:00 WIB Rabu masih Selasa 17:00 UTC
      expect(watchlistStamp(stamps, wib(10, 0, 0))?.asOf, isNull);
      expect(watchlistStamp(stamps, wib(10, 0, 0))?.date, tue9);
    });
  });

  group('PriceStamp.fromJson', () {
    test('date + as_of ISO +07:00', () {
      final PriceStamp? s = PriceStamp.fromJson(<String, dynamic>{
        'date': '2025-12-09',
        'as_of': '2025-12-09T10:30:12+07:00',
      });
      expect(s?.date, tue9);
      expect(s?.asOf, DateTime.utc(2025, 12, 9, 3, 30, 12));
    });

    test('kunci tanggal lain (IHSG: data_date), as_of null', () {
      final PriceStamp? s = PriceStamp.fromJson(
        <String, dynamic>{'date': '2025-12-09T19:38:35+07:00', 'data_date': '2025-12-08', 'as_of': null},
        dateKey: 'data_date',
      );
      expect(s?.date, mon8);
      expect(s?.asOf, isNull);
    });

    test('tanpa tanggal (backend lama) -> null', () {
      expect(PriceStamp.fromJson(<String, dynamic>{'last': 1}), isNull);
      expect(PriceStamp.fromJson(<String, dynamic>{'date': 'rusak'}), isNull);
    });
  });

  group('parseDataAsOf (header X-Data-As-Of)', () {
    test('ISO dengan zona -> UTC', () {
      expect(parseDataAsOf('2026-12-08T10:00:00+07:00'), DateTime.utc(2026, 12, 8, 3));
      expect(parseDataAsOf('2026-12-08T03:00:00Z'), DateTime.utc(2026, 12, 8, 3));
    });

    test('kosong, rusak, atau tanpa zona -> null', () {
      for (final Object? v in <Object?>[null, '', 'rusak', '2026-12-08T10:00:00', 5]) {
        expect(parseDataAsOf(v), isNull, reason: '$v');
      }
    });
  });

  test('formatHariTanggal', () {
    expect(formatHariTanggal(fri5), 'Jum, 5 Des');
    expect(formatHariTanggal(DateTime.utc(2025, 12, 7)), 'Min, 7 Des');
    expect(formatHariTanggal(DateTime.utc(2026, 1, 12)), 'Sen, 12 Jan');
  });
}
