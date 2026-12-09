import 'dart:async';
import 'dart:typed_data';

import 'package:cuan_app/data/model/broker_summary_row.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/broker_info_page.dart';
import 'package:cuan_app/pages/screen/daftar_broker_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Service palsu: setiap permintaan menunggu sampai tes menyelesaikannya.
class _FakeStocks implements StocksService {
  final summary = <Completer<List<BrokerSummaryRow>>>[];
  final summaryTypes = <String>[];
  final brokers = <Completer<List<Map<String, dynamic>>>>[];

  @override
  Future<List<BrokerSummaryRow>> fetchBrokerSummary(
    String ticker, {
    DateTime? tradeDate,
    String investor = 'all',
    String brokerType = 'all',
    bool net = false,
    int limit = 300,
  }) {
    summaryTypes.add(brokerType);
    final c = Completer<List<BrokerSummaryRow>>();
    summary.add(c);
    return c.future;
  }

  @override
  Future<List<Map<String, dynamic>>> listBrokers({
    String? category,
    String? q,
    int limit = 500,
    int offset = 0,
  }) {
    final c = Completer<List<Map<String, dynamic>>>();
    brokers.add(c);
    return c.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Server tiruan yang selalu menjawab 429 (kuota Invezgo/backend habis) dengan Retry-After.
class _TooManyRequests implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"detail":"Too Many Requests"}',
    429,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      'retry-after': ['30'],
    },
  );

  @override
  void close({bool force = false}) {}
}

List<BrokerSummaryRow> _rows(List<String> buyers) => [
  for (final b in buyers)
    BrokerSummaryRow(
      buyerCode: b,
      sellerCode: 'S$b',
      bVal: 1000,
      bLot: 10,
      bAvg: 100,
      sVal: 900,
      sLot: 9,
      sAvg: 99,
    ),
];

/// Opasitas efektif [f]: hasil kali semua lapisan pudar di atasnya.
double _visible(WidgetTester t, Finder f) {
  var v = 1.0;
  for (final w in t.widgetList(
    find.ancestor(
      of: f,
      matching: find.byWidgetPredicate(
        (w) => w is FadeTransition || w is Opacity,
      ),
    ),
  )) {
    v *= w is FadeTransition ? w.opacity.value : (w as Opacity).opacity;
  }
  return v;
}

Widget _app(_FakeStocks svc, Widget page, {Object? arguments}) =>
    Provider<StocksService>.value(
      value: svc,
      child: MaterialApp(
        onGenerateRoute: (_) => MaterialPageRoute(
          settings: RouteSettings(arguments: arguments),
          builder: (_) => page,
        ),
      ),
    );

bool _chipSelected(WidgetTester t, String label) => t
    .widget<ChoiceChip>(
      find.ancestor(of: find.text(label), matching: find.byType(ChoiceChip)),
    )
    .selected;

void main() {
  group('Informasi Broker', () {
    Future<_FakeStocks> open(WidgetTester t) async {
      await t.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final svc = _FakeStocks();
      await t.pumpWidget(
        _app(
          svc,
          const BrokerInfoPage(),
          arguments: const {'ticker': 'BBCA', 'companyName': 'Bank BCA'},
        ),
      );
      await t.pump();
      return svc;
    }

    Future<void> answer(WidgetTester t, _FakeStocks svc, List<String> b) async {
      svc.summary.last.complete(_rows(b));
      await t.pump();
      svc.brokers.last.complete(const []);
      await t.pump();
    }

    testWidgets('data tiba: baris tabel muncul bertahap', (t) async {
      final svc = await open(t);
      expect(find.text('YP'), findsNothing);

      await answer(t, svc, ['YP', 'CC', 'AK', 'ZP']);
      await t.pump(const Duration(milliseconds: 300)); // skeleton memudar
      await t.pump(const Duration(milliseconds: 60));
      // Baris pertama sudah mulai, baris keempat masih menunggu gilirannya.
      expect(
        _visible(t, find.text('YP')),
        greaterThan(_visible(t, find.text('ZP'))),
      );

      await t.pumpAndSettle();
      expect(_visible(t, find.text('YP')), 1);
      expect(_visible(t, find.text('ZP')), 1);
    });

    testWidgets('ganti filter: header dan filter tetap, hanya tabel memuat', (
      t,
    ) async {
      final svc = await open(t);
      await answer(t, svc, ['YP', 'CC']);
      await t.pumpAndSettle();
      expect(_chipSelected(t, 'Semua'), isTrue);

      await t.tap(find.text('Asing'));
      await t.pump();
      expect(svc.summaryTypes.last, 'foreign');
      // Halaman tidak diganti skeleton penuh: header & filter masih ada,
      // dan pill yang baru dipilih langsung tersorot.
      expect(find.text('Bank BCA'), findsOneWidget);
      expect(_chipSelected(t, 'Asing'), isTrue);
      expect(_chipSelected(t, 'Semua'), isFalse);
      expect(find.byType(Shimmer), findsOneWidget); // skeleton di tempat tabel

      await answer(t, svc, ['RX']);
      await t.pumpAndSettle();
      expect(find.text('RX'), findsOneWidget);
      expect(find.text('YP'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('Daftar Broker', () {
    Map<String, dynamic> broker(String code, String cat) => {
      'code': code,
      'name': 'Sekuritas $code',
      'category': cat,
    };

    Future<_FakeStocks> open(WidgetTester t) async {
      await t.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final svc = _FakeStocks();
      await t.pumpWidget(_app(svc, const DaftarBrokerPage()));
      await t.pump();
      return svc;
    }

    testWidgets('filter tampil sejak awal, baris muncul bertahap', (t) async {
      final svc = await open(t);
      // Belum ada data, tapi filter dan judul kolom sudah tampil.
      expect(find.text('Local Broker'), findsWidgets);
      expect(find.text('Kode'), findsOneWidget);
      expect(find.byType(Shimmer), findsOneWidget); // skeleton daftar

      svc.brokers.last.complete([
        broker('AA', 'local'),
        broker('BB', 'local'),
        broker('CC', 'local'),
        broker('DD', 'local'),
      ]);
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(
        _visible(t, find.text('AA')),
        greaterThan(_visible(t, find.text('DD'))),
      );
      await t.pumpAndSettle();
      expect(_visible(t, find.text('DD')), 1);
    });

    testWidgets('layar tinggi: baris bawah yang terlihat tidak tampil duluan', (
      t,
    ) async {
      final svc = await open(t);
      await t.binding.setSurfaceSize(const Size(600, 1600));
      await t.pump();
      svc.brokers.last.complete([
        for (var i = 0; i < 40; i++)
          broker('B${i.toString().padLeft(2, '0')}', 'local'),
      ]);
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));

      // Baris ke-21 terlihat di layar, tapi masih menunggu gilirannya
      // (dulu baris di atas indeks 12 langsung tampil penuh).
      final row20 = find.text('B20');
      expect(t.getRect(row20).bottom, lessThan(1600));
      expect(_visible(t, row20), 0);
      expect(_visible(t, find.text('B00')), greaterThan(0));

      await t.pumpAndSettle();
      expect(_visible(t, row20), 1);
    });

    testWidgets('ganti filter: legenda jenis lain meredup', (t) async {
      final svc = await open(t);
      svc.brokers.last.complete([broker('AA', 'local')]);
      await t.pumpAndSettle();

      double legendOpacity(String label) => t
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.text(label).last,
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;

      // Filter awal: Local.
      expect(legendOpacity('Local Broker'), 1);
      expect(legendOpacity('Foreign Broker'), lessThan(1));

      await t.tap(find.text('Semuanya'));
      await t.pump();
      expect(find.text('Kode'), findsOneWidget); // header tetap
      expect(legendOpacity('Foreign Broker'), 1);

      svc.brokers.last.complete([broker('YU', 'foreign')]);
      await t.pumpAndSettle();
      expect(find.text('YU'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('Broker 429', () {
    StocksService service() => StocksService.withDio(
      Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = _TooManyRequests(),
    );

    test('fetchBrokerSummary meneruskan 429, bukan daftar kosong', () async {
      await expectLater(
        service().fetchBrokerSummary('BBCA'),
        throwsA(
          isA<DioException>().having((e) => e.response?.statusCode, 'status', 429),
        ),
      );
    });

    testWidgets('Informasi Broker: pesan 429 + Coba lagi, bukan Tidak ada data', (t) async {
      await t.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        Provider<StocksService>.value(
          value: service(),
          child: MaterialApp(
            onGenerateRoute: (_) => MaterialPageRoute(
              settings: const RouteSettings(
                arguments: {'ticker': 'BBCA', 'companyName': 'Bank BCA'},
              ),
              builder: (_) => const BrokerInfoPage(),
            ),
          ),
        ),
      );
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pumpAndSettle();
      expect(find.text('Terlalu banyak percobaan. Coba lagi dalam 30 detik.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Tidak ada data'), findsNothing);
    });
  });
}
