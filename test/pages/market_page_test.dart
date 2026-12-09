import 'package:cuan_app/components/state_views.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/market_page.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeStocks implements StocksService {
  final List<String> calls = <String>[];

  /// Filter yang gagal (lempar galat) dan yang kosong.
  final Set<String> failing = <String>{};
  final Set<String> empty = <String>{};

  @override
  Future<({List<StockListItem> items, DateTime? asOf})> listTop({
    required String filter,
    int limit = 50,
  }) async {
    calls.add('listTop $filter');
    if (failing.contains(filter)) throw Exception('timeout');
    return (
      items: empty.contains(filter)
          ? <StockListItem>[]
          : <StockListItem>[
              StockListItem(ticker: 'BBCA', companyName: 'Bank BCA', lastPrice: 1000),
            ],
      asOf: null,
    );
  }

  @override
  Future<List<StockListItem>> list({String? filter, int limit = 10}) async {
    calls.add('list $filter $limit');
    return <StockListItem>[];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuth implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<StocksProvider> _open(WidgetTester t, _FakeStocks svc) async {
  final StocksProvider p = StocksProvider(svc, _FakeAuth());
  await t.pumpWidget(
    ChangeNotifierProvider<StocksProvider>.value(
      value: p,
      child: const MaterialApp(home: MarketPage()),
    ),
  );
  await t.pump();
  await t.pump();
  return p;
}

void main() {
  testWidgets('Top Gainers gagal -> pesan galat + Coba lagi memuat ulang', (t) async {
    final _FakeStocks svc = _FakeStocks()..failing.add('top_gainers');
    await _open(t, svc);
    expect(find.byType(ErrorState), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);

    svc.failing.clear();
    final int before = svc.calls.where((String c) => c == 'listTop top_gainers').length;
    await t.tap(find.text('Coba lagi'));
    await t.pump();
    await t.pump();
    expect(svc.calls.where((String c) => c == 'listTop top_gainers').length, before + 1);
    expect(find.byType(ErrorState), findsNothing);
    expect(find.text('BBCA'), findsOneWidget);
  });

  testWidgets('daftar kosong tanpa galat -> EmptyState', (t) async {
    final _FakeStocks svc = _FakeStocks()..empty.add('top_gainers');
    await _open(t, svc);
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.byType(ErrorState), findsNothing);
  });

  testWidgets('Market tidak memanggil daftar top_* 50 yang tidak ditampilkan', (t) async {
    final _FakeStocks svc = _FakeStocks();
    await _open(t, svc);
    expect(svc.calls.where((String c) => c.startsWith('list ')), isEmpty);
    expect(find.text('BBCA'), findsOneWidget, reason: 'segmen yang tampil dimuat saat dibuka');
  });
}
