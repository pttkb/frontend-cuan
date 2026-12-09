import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/market_search_page.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

StockListItem _s(String code, String name) =>
    StockListItem.fromJson({'ticker': code, 'company_name': name});

final _all = [
  _s('AABB', 'Abadi Bank'),
  _s('BBCA', 'Bank Central Asia'),
  _s('BBRI', 'Bank Rakyat Indonesia'),
  _s('GOTO', 'GoTo Gojek Tokopedia'),
  _s('TLKM', 'Telkom Indonesia'),
];

class _FakeStocks implements StocksService {
  bool fail = false;

  @override
  Future<List<StockListItem>> list({String? filter, int limit = 10}) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (fail) throw Exception('Server sedang gangguan.');
    return _all;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _frames(WidgetTester t, int ms) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

double _opacity(WidgetTester t, Finder f) {
  var o = 1.0;
  for (final w in t.widgetList<FadeTransition>(
    find.ancestor(of: f, matching: find.byType(FadeTransition)),
  )) {
    o *= w.opacity.value;
  }
  return o;
}

Future<_FakeStocks> _open(WidgetTester t, {bool reduce = false}) async {
  t.view.physicalSize = const Size(420, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final svc = _FakeStocks();
  await t.pumpWidget(
    Provider<StocksService>.value(
      value: svc,
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(context, searchRoute()),
                child: const Text('CARI'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return svc;
}

void main() {
  group('searchStocks', () {
    test('kode persis dan berawalan lebih dulu', () {
      expect(searchStocks(_all, 'bb').map((s) => s.ticker), [
        'BBCA',
        'BBRI',
        'AABB',
      ]);
      expect(searchStocks(_all, 'tlkm').first.ticker, 'TLKM');
    });

    test('kata di nama perusahaan', () {
      expect(searchStocks(_all, 'indo').map((s) => s.ticker), ['BBRI', 'TLKM']);
      expect(searchStocks(_all, 'bank').first.ticker, 'AABB'); // urutan A–Z
    });

    test('kosong = semua', () {
      expect(searchStocks(_all, '  '), _all);
    });
  });

  group('stockForSubmit (tombol cari di keyboard)', () {
    test('kode persis -> dibuka', () {
      expect(
        stockForSubmit(searchStocks(_all, 'bbca'), 'bbca')?.ticker,
        'BBCA',
      );
    });
    test('hasil tinggal satu -> dibuka', () {
      expect(
        stockForSubmit(searchStocks(_all, 'gojek'), 'gojek')?.ticker,
        'GOTO',
      );
    });
    test('banyak hasil -> tidak membuka apa pun', () {
      expect(stockForSubmit(searchStocks(_all, 'bank'), 'bank'), isNull);
      expect(stockForSubmit(_all, ''), isNull);
    });
  });

  testWidgets('iOS: geser dari tepi kiri menutup Pencarian', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _open(t);
    await t.tap(find.text('CARI'));
    await _frames(t, 900);
    expect(find.byType(TextField), findsOneWidget);

    final g = await t.startGesture(const Offset(5, 450));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(18, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await _frames(t, 900);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('CARI'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  test('searchRoute tetap MaterialPageRoute (gesture kembali bawaan)', () {
    expect(searchRoute(), isA<MaterialPageRoute<dynamic>>());
  });

  testWidgets('halaman memudar masuk, lalu hasil muncul bertahap', (t) async {
    await _open(t);
    await t.tap(find.text('CARI'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final field = find.byType(TextField);
    final mid = _opacity(t, field);
    expect(mid, greaterThan(0));
    expect(mid, lessThan(1));

    await t.pump(const Duration(milliseconds: 60)); // data baru tiba
    await t.pump(const Duration(milliseconds: 40));
    final first = _opacity(t, find.text('AABB'));
    final last = _opacity(t, find.text('TLKM'));
    expect(first, greaterThan(last)); // baris bawah menyusul

    await _frames(t, 500);
    expect(_opacity(t, find.text('TLKM')), 1);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('mengetik: hasil diurutkan, bagian cocok disorot', (t) async {
    await _open(t);
    await t.tap(find.text('CARI'));
    await _frames(t, 900);

    await t.enterText(find.byType(TextField), 'bb');
    await _frames(t, 600);
    // Urutan dari posisi di layar (baris teks berwarna = Text.rich).
    double y(String code) =>
        t.getTopLeft(find.text(code, findRichText: true)).dy;
    expect(y('BBCA'), lessThan(y('BBRI')));
    expect(y('BBRI'), lessThan(y('AABB')));
    expect(find.text('GOTO', findRichText: true), findsNothing);
    expect(find.byTooltip('Hapus'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'zzz');
    await _frames(t, 400);
    expect(find.text('Saham tidak ditemukan'), findsOneWidget);

    await t.tap(find.byTooltip('Hapus'));
    await _frames(t, 400);
    expect(find.text('TLKM'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('gagal memuat: Coba lagi', (t) async {
    final svc = await _open(t);
    svc.fail = true;
    await t.tap(find.text('CARI'));
    await _frames(t, 700);
    expect(find.text('Daftar saham belum bisa dimuat'), findsOneWidget);
    svc.fail = false;
    await t.tap(find.text('Coba lagi'));
    await _frames(t, 800);
    expect(find.text('BBCA'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('animasi HP dimatikan: langsung tampil', (t) async {
    await _open(t, reduce: true);
    await t.tap(find.text('CARI'));
    await t.pump();
    await t.pump();
    expect(_opacity(t, find.byType(TextField)), 1);
    await t.pump(const Duration(milliseconds: 60));
    await t.pump();
    expect(_opacity(t, find.text('TLKM')), 1);
    await t.pumpWidget(const SizedBox());
  });
}
