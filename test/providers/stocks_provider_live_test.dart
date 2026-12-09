import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/utils/price_freshness.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_web_socket.dart';

class _FakeStocks implements StocksService {
  List<String> watch = <String>['BBCA', 'TLKM'];

  @override
  Future<List<StockListItem>> list({String? filter, int limit = 10}) async =>
      <StockListItem>[
        for (final String t in watch)
          StockListItem(ticker: t, companyName: t, lastPrice: 1000, prevClose: 990),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuth implements AuthService {
  _FakeAuth(this.stocks);
  final _FakeStocks stocks;

  @override
  Future<void> addWatchlist(String ticker) async => stocks.watch.add(ticker);

  @override
  Future<void> deleteWatchlist(String ticker) async => stocks.watch.remove(ticker);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DateTime wib(int hour, int minute) =>
    DateTime.utc(2025, 12, 9, hour, minute).subtract(const Duration(hours: 7));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeStocks stocks;
  late FakeConnector connect;
  late StocksProvider p;
  late int notified;

  Set<String> symbolsOf(FakeWebSocket s) =>
      (s.uri.queryParameters['symbols'] ?? '').split(',').toSet();

  setUp(() {
    stocks = _FakeStocks();
    connect = FakeConnector();
    p = StocksProvider(
      stocks,
      _FakeAuth(stocks),
      openSocket: (Uri uri) => LiveSocket(uri, connect: connect.call),
    );
    notified = 0;
    p.addListener(() => notified++);
  });

  tearDown(() => p.dispose());

  test('Watchlist live: satu socket berisi semua ticker', () async {
    await p.fetchWatchlist();
    p.setWatchlistLive(true);
    expect(connect.sockets, hasLength(1));
    expect(connect.last.uri.path, '/ws/prices');
    expect(symbolsOf(connect.last), <String>{'BBCA', 'TLKM'});
  });

  test('tambah saham -> socket lama ditutup, socket baru berisi saham itu',
      () async {
    await p.fetchWatchlist();
    p.setWatchlistLive(true);
    final FakeWebSocket first = connect.last;
    await p.addToWatchlist('ASII');
    expect(first.closedByClient, isTrue);
    expect(connect.sockets, hasLength(2));
    expect(symbolsOf(connect.last), <String>{'BBCA', 'TLKM', 'ASII'});

    await p.fetchWatchlist(force: true); // kumpulan sama
    expect(connect.sockets, hasLength(2), reason: 'tidak menyambung ulang');
    expect(connect.last.closedByClient, isFalse);
  });

  test('hapus sampai kosong -> socket ditutup, tidak ada socket tanpa simbol',
      () async {
    await p.fetchWatchlist();
    p.setWatchlistLive(true);
    await p.removeFromWatchlist('BBCA');
    expect(symbolsOf(connect.last), <String>{'TLKM'});
    await p.removeFromWatchlist('TLKM');
    expect(connect.last.closedByClient, isTrue);
    expect(connect.sockets.where((FakeWebSocket s) => symbolsOf(s).contains('')),
        isEmpty);
    expect(connect.sockets, hasLength(2));
  });

  test('live tidak diinginkan -> socket ditutup dan tidak dibuka lagi',
      () async {
    await p.fetchWatchlist();
    p.setWatchlistLive(true);
    p.setWatchlistLive(false);
    expect(connect.last.closedByClient, isTrue);
    await p.addToWatchlist('ASII');
    expect(connect.sockets, hasLength(1));
    p.setWatchlistLive(true);
    expect(symbolsOf(connect.last), <String>{'BBCA', 'TLKM', 'ASII'});
  });

  test('tick memperbarui harga dan cap; harga sama tidak mengubah daftar',
      () async {
    await p.fetchWatchlist();
    p.setWatchlistLive(true);
    connect.last.accept();
    await pumpEventQueue();
    expect(p.watchStatus, LiveStatus.connected);

    const String tick = '{"type":"tick","data":{'
        '"BBCA":{"symbol":"BBCA","last":1010,"change_point":20,"change_pct":2.02,'
        '"date":"2025-12-09","as_of":"2025-12-09T10:30:00+07:00"},'
        '"TLKM":{"symbol":"TLKM","last":1000,"change_point":10,"change_pct":1.01,'
        '"date":"2025-12-09","as_of":"2025-12-09T10:15:00+07:00"}}}';
    connect.last.serverSend(tick);
    await pumpEventQueue();
    final StockListItem bbca = p.watchlist!.first;
    expect(bbca.lastPrice, 1010);
    expect(bbca.changePoint, 20);
    expect(p.watchlistStampNow(wib(10, 45)),
        PriceStamp(date: DateTime.utc(2025, 12, 9), asOf: wib(10, 15)));

    // Pesan yang sama lagi (mis. setelah menyambung ulang): daftar tidak berubah
    final List<StockListItem> before = List<StockListItem>.of(p.watchlist!);
    final int n = notified;
    connect.last.serverSend(tick);
    await pumpEventQueue();
    expect(identical(p.watchlist![0], before[0]), isTrue);
    expect(identical(p.watchlist![1], before[1]), isTrue);
    expect(notified, n);
  });

  test('saham yang dihapus tidak ikut cap Watchlist', () async {
    await p.fetchWatchlist();
    p.setWatchlistLive(true);
    connect.last.accept();
    connect.last.serverSend('{"type":"tick","data":{'
        '"BBCA":{"last":1,"date":"2025-12-09","as_of":"2025-12-09T09:00:00+07:00"},'
        '"TLKM":{"last":1,"date":"2025-12-09","as_of":"2025-12-09T10:00:00+07:00"}}}');
    await pumpEventQueue();
    await p.removeFromWatchlist('BBCA');
    expect(p.watchlistStampNow(wib(10, 45))?.asOf, wib(10, 0));
  });

  test('IHSG live: socket /ws/ihsg, cap dari data_date/as_of, status diteruskan',
      () async {
    p.setIhsgLive(true);
    expect(connect.last.uri.path, '/ws/ihsg');
    p.setIhsgLive(true);
    expect(connect.sockets, hasLength(1), reason: 'tidak membuka dua kali');

    final int n = notified;
    connect.last.accept();
    await pumpEventQueue();
    expect(p.ihsgStatus, LiveStatus.connected);
    expect(notified, greaterThan(n));

    connect.last.serverSend('{"type":"ihsg_tick","data":{"symbol":"COMPOSITE",'
        '"last":5262.5,"change_point":12.5,"change_pct":0.24,'
        '"date":"2025-12-09T19:38:35+07:00","data_date":"2025-12-09",'
        '"as_of":"2025-12-09T16:16:00+07:00"}}');
    await pumpEventQueue();
    expect(p.ihsgLast, 5262.5);
    expect(p.ihsgStamp,
        PriceStamp(date: DateTime.utc(2025, 12, 9), asOf: wib(16, 16)));

    p.setIhsgLive(false);
    expect(connect.last.closedByClient, isTrue);
  });
}
