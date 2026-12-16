import 'dart:async';

import 'package:cuan_app/components/foreign_domestic_card.dart';
import 'package:cuan_app/components/foreign_flow_card.dart';
import 'package:cuan_app/components/foreign_flow_chart.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/foreign_flow.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/foreign_flow_page.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/utils/foreign_flow_view.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

/// Service palsu: setiap permintaan menunggu sampai tes menyelesaikannya.
class _FakeStocks implements StocksService {
  final List<Completer<ForeignFlowSeries>> series = <Completer<ForeignFlowSeries>>[];
  final List<String> seriesTickers = <String>[];
  final List<Completer<ForeignFlowDay>> days = <Completer<ForeignFlowDay>>[];
  final List<DateTime> dayDates = <DateTime>[];
  final List<Completer<List<ForeignFlowDay>>> bs = <Completer<List<ForeignFlowDay>>>[];
  final List<List<DateTime>> bsDates = <List<DateTime>>[];

  @override
  Future<ForeignFlowSeries> fetchForeignFlow(String ticker) {
    seriesTickers.add(ticker);
    final Completer<ForeignFlowSeries> c = Completer<ForeignFlowSeries>();
    series.add(c);
    return c.future;
  }

  @override
  Future<ForeignFlowDay> fetchForeignFlowDay(String ticker, DateTime date) {
    dayDates.add(date);
    final Completer<ForeignFlowDay> c = Completer<ForeignFlowDay>();
    days.add(c);
    return c.future;
  }

  @override
  Future<List<ForeignFlowDay>> fetchForeignFlowBuySell(String ticker, List<DateTime> dates) {
    bsDates.add(List<DateTime>.of(dates));
    final Completer<List<ForeignFlowDay>> c = Completer<List<ForeignFlowDay>>();
    bs.add(c);
    return c.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Seri net asing BBCA 10 Nov - 10 Des 2026 (rencana 11, Data patokan).
const List<(String, double)> _bbcaNet = <(String, double)>[
  ('2026-11-10', 81608110000),
  ('2026-11-11', 51910432500),
  ('2026-11-12', 246978432500),
  ('2026-11-13', -41665107500),
  ('2026-11-16', 106295002500),
  ('2026-11-17', -249362102500),
  ('2026-11-18', 689824495000),
  ('2026-11-19', -321284120000),
  ('2026-11-20', -344347332500),
  ('2026-11-23', 174546990000),
  ('2026-11-24', 409646237500),
  ('2026-11-25', 323028320000),
  ('2026-11-26', 283058990000),
  ('2026-11-27', 250720577500),
  ('2026-11-30', 69118875000),
  ('2026-12-01', 420485190000),
  ('2026-12-02', 353711050000),
  ('2026-12-03', -634165670000),
  ('2026-12-04', 328660697500),
  ('2026-12-07', -55553940000),
  ('2026-12-08', 167570940000),
  ('2026-12-09', -51965312500),
  ('2026-12-10', 224085987500),
];

/// Satu hari sengaja tanpa harga penutupan: garis harga terputus, bukan galat.
List<ForeignFlowRow> _bbcaRows() => <ForeignFlowRow>[
  for (final (int i, (String day, double net)) in _bbcaNet.indexed)
    ForeignFlowRow(date: DateTime.parse(day), net: net, close: i == 5 ? null : 5800.0 + i * 10),
];

final DateTime _lastDay = DateTime(2026, 12, 10);

ForeignFlowSeries _series({List<ForeignFlowRow>? rows, DateTime? asOf, bool noAsOf = false}) =>
    ForeignFlowSeries(
      ticker: 'BBCA',
      lastDay: _lastDay,
      asOf: noAsOf ? null : (asOf ?? DateTime.utc(2026, 12, 10, 12, 31)),
      rows: rows ?? _bbcaRows(),
      candles: <ForeignFlowCandle>[
        for (final ForeignFlowRow row in _bbcaRows())
          if (row.close case final double close) _candle(row.date, close),
      ],
    );

ForeignFlowCandle _candle(DateTime date, double close, {double? open}) => ForeignFlowCandle(
  date: date,
  open: open ?? close - 25,
  high: close + 50,
  low: close - 75,
  close: close,
);

/// Rincian 10 Des 2026 (Data patokan).
final ForeignFlowDay _day10 = ForeignFlowDay(
  date: DateTime(2026, 12, 10),
  foreignBuy: 454182872500,
  foreignSell: 230096885000,
  net: 224085987500,
  foreignPct: 61.09,
  domesticPct: 38.91,
  netLot: 374241,
  netFreq: 7057,
  avgBuy: 5986.53,
  avgSell: 5985.34,
);

/// Rincian tanggal lain: net jual, jadi lot dan frekuensinya negatif.
ForeignFlowDay _daySell(DateTime date) => ForeignFlowDay(
  date: date,
  foreignBuy: 100000000000,
  foreignSell: 151965312500,
  net: -51965312500,
  foreignPct: 40,
  domesticPct: 60,
  netLot: -86000,
  netFreq: -1200,
  avgBuy: 5900.4,
  avgSell: 5910.6,
);

/// Nilai dan volume ADRO dari tangkapan layar Stockbit kiriman tim.
const ForeignFlowSplit _adroValue = ForeignFlowSplit(
  foreignBuy: 8420000000,
  foreignSell: 36910000000,
  domesticBuy: 90940000000,
  domesticSell: 62450000000,
);
const ForeignFlowSplit _adroVolume = ForeignFlowSplit(
  foreignBuy: 3560000,
  foreignSell: 15620000,
  domesticBuy: 38490000,
  domesticSell: 26430000,
);

/// Jawab semua permintaan F. Buy/F. Sell yang masih menunggu: 10 Des sama dengan Data patokan, 9 Des
/// tanpa data, tanggal lain beli 100 B dan jual 200 B.
void _answerAll(_FakeStocks svc) {
  for (final (int i, Completer<List<ForeignFlowDay>> c) in svc.bs.indexed) {
    if (c.isCompleted) continue;
    c.complete(<ForeignFlowDay>[
      for (final DateTime d in svc.bsDates[i])
        if (d == DateTime(2026, 12, 10))
          ForeignFlowDay(date: d, foreignBuy: 454182872500, foreignSell: 230096885000)
        else if (d == DateTime(2026, 12, 9))
          ForeignFlowDay(date: d)
        else
          ForeignFlowDay(date: d, foreignBuy: 100000000000, foreignSell: 200000000000),
    ]);
  }
}

const String _brake = 'Batas data saham hari ini sudah tercapai. Coba lagi besok.';

final RequestOptions _req = RequestOptions(path: '/x');

DioException _status(int code, String detail) => DioException(
  requestOptions: _req,
  type: DioExceptionType.badResponse,
  response: Response<dynamic>(
    requestOptions: _req,
    statusCode: code,
    data: <String, dynamic>{'detail': detail},
  ),
);

Widget _host(Widget child, {double textScale = 1}) => MaterialApp(
  builder: (BuildContext context, Widget? page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
    child: page!,
  ),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

Future<_FakeStocks> _open(
  WidgetTester t, {
  Size size = const Size(600, 2400),
  double textScale = 1,
}) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  final _FakeStocks svc = _FakeStocks();
  await t.pumpWidget(
    Provider<StocksService>.value(
      value: svc,
      child: MaterialApp(
        builder: (BuildContext context, Widget? page) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: page!,
        ),
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          settings: const RouteSettings(
            arguments: <String, dynamic>{'ticker': 'BBCA', 'companyName': 'Bank Central Asia Tbk.'},
          ),
          builder: (_) => const ForeignFlowPage(),
        ),
      ),
    ),
  );
  await t.pump();
  return svc;
}

/// Halaman terbuka dengan seri BBCA dan rincian 10 Des sudah tiba.
Future<_FakeStocks> _loaded(
  WidgetTester t, {
  Size size = const Size(600, 2400),
  double textScale = 1,
  ForeignFlowSeries? series,
}) async {
  final _FakeStocks svc = await _open(t, size: size, textScale: textScale);
  svc.series.single.complete(series ?? _series());
  await t.pump();
  svc.days.single.complete(_day10);
  await t.pumpAndSettle();
  return svc;
}

final Finder _card = find.byType(ForeignFlowCard);

Finder _inCard(String text) => find.descendant(of: _card, matching: find.text(text));

/// Baris tabel untuk satu tanggal ("2026-12-10").
Finder _row(String day) => find.byKey(ValueKey<String>('foreign-flow-row-$day'));

Finder _inRow(String day, String text) => find.descendant(of: _row(day), matching: find.text(text));

final Finder _rows = find.byWidgetPredicate((Widget w) {
  final Key? key = w.key;
  return key is ValueKey<String> && key.value.startsWith('foreign-flow-row-');
});

ForeignFlowChart _chart(WidgetTester t) => t.widget<ForeignFlowChart>(find.byType(ForeignFlowChart));

/// Baris tabel itu ditandai sebagai tanggal terpilih.
bool _rowSelected(WidgetTester t, String day) =>
    t
        .widget<Semantics>(find.descendant(of: _row(day), matching: find.byType(Semantics)).first)
        .properties
        .selected ==
    true;

void main() {
  group('Halaman Foreign Flow', () {
    testWidgets('termuat: kartu, grafik, tabel, dan jam data', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t);

      expect(svc.seriesTickers, <String>['BBCA']);
      expect(find.text('Foreign Flow · BBCA'), findsOneWidget);
      expect(find.text('Net Foreign Flow'), findsOneWidget);
      expect(find.text('10 Nov 26 – 10 Dec 26'), findsOneWidget);

      for (final String text in <String>[
        '10 Dec 26',
        'Net Foreign Buy',
        'Rp 224.09 B',
        'Foreign Buy',
        'Rp 454.18 B',
        'Foreign Sell',
        'Rp 230.10 B',
        'Asing 61.09%',
        'Domestik 38.91%',
        'N. Lot',
        '+374.24 K',
        'N. Freq',
        '+7.06 K',
        'Avg Beli',
        '5,987',
        'Avg Jual',
        '5,985',
      ]) {
        expect(_inCard(text), findsOneWidget, reason: text);
      }
      expect(_inCard('Net Foreign Sell'), findsNothing);

      for (final String text in <String>['1W', '1M', '3M', 'YTD', '1Y', 'Harga', 'Net F Buy', 'Net F Sell']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(_chart(t).points, hasLength(23));

      for (final String text in <String>['Tanggal', 'F. Buy', 'F. Sell', 'Net Foreign']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      // F Flow (jumlah berjalan) tidak lagi di tabel; masih dipakai garis grafik candle.
      for (final String text in <String>['Net Asing', 'F Flow']) {
        expect(find.text(text), findsNothing, reason: text);
      }
      expect(_rows, findsNWidgets(23));
      expect(_inRow('2026-12-10', '10 Dec 26'), findsOneWidget);
      expect(_inRow('2026-12-10', '+Rp 224.09 B'), findsOneWidget);
      expect(_inRow('2026-12-10', '+Rp 2.48 T'), findsNothing);
      expect(_inRow('2026-12-09', '09 Dec 26'), findsOneWidget);
      expect(_inRow('2026-12-09', '-Rp 51.97 B'), findsOneWidget);
      expect(_inRow('2026-12-09', '+Rp 2.26 T'), findsNothing);
      // Terbaru di atas.
      expect(t.getTopLeft(_row('2026-12-10')).dy, lessThan(t.getTopLeft(_row('2026-12-09')).dy));
      expect(t.getTopLeft(_row('2026-12-09')).dy, lessThan(t.getTopLeft(_row('2026-11-10')).dy));

      expect(
        find.text('Data akhir hari, pasar reguler. Diperbarui 10 Dec 26, 19:31 WIB'),
        findsOneWidget,
      );
      expect(find.textContaining(RegExp('live', caseSensitive: false)), findsNothing);

      // Rincian diminta tepat sekali, untuk baris terbaru.
      expect(svc.series, hasLength(1));
      expect(svc.dayDates, <DateTime>[DateTime(2026, 12, 10)]);
      expect(t.takeException(), isNull);
    });

    testWidgets('net tampil dari seri sebelum rincian selesai', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));

      expect(_inCard('10 Dec 26'), findsOneWidget);
      expect(_inCard('Net Foreign Buy'), findsOneWidget);
      expect(_inCard('Rp 224.09 B'), findsOneWidget);
      expect(find.text('Rp 454.18 B'), findsNothing);
      expect(find.text('Rincian beli dan jual belum tersedia untuk tanggal ini.'), findsNothing);
      expect(find.bySemanticsLabel('Memuat rincian'), findsOneWidget);
      expect(_rows, findsNWidgets(23)); // tabel tidak menunggu rincian

      svc.days.single.complete(_day10);
      await t.pumpAndSettle();
      expect(_inCard('Rp 454.18 B'), findsOneWidget);
    });

    testWidgets('ganti rentang: tanpa permintaan baru, tanggal terpilih tetap', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t);

      await t.tap(find.text('1W'));
      await t.pumpAndSettle();

      expect(find.text('03 Dec 26 – 10 Dec 26'), findsOneWidget);
      expect(_rows, findsNWidgets(6));
      expect(_chart(t).points, hasLength(6));
      expect(_inRow('2026-12-10', '+Rp 224.09 B'), findsOneWidget);
      expect(_inRow('2026-12-03', '-Rp 634.17 B'), findsOneWidget);
      expect(_row('2026-12-02'), findsNothing);
      expect(_inCard('10 Dec 26'), findsOneWidget);
      expect(_inCard('Rp 454.18 B'), findsOneWidget);

      await t.tap(find.text('1Y'));
      await t.pumpAndSettle();
      expect(find.text('10 Dec 25 – 10 Dec 26'), findsOneWidget);
      expect(_rows, findsNWidgets(23));

      await t.tap(find.text('YTD'));
      await t.pumpAndSettle();
      expect(find.text('01 Jan 26 – 10 Dec 26'), findsOneWidget);

      await t.tap(find.text('3M'));
      await t.pumpAndSettle();
      expect(find.text('10 Sep 26 – 10 Dec 26'), findsOneWidget);

      expect(svc.series, hasLength(1));
      expect(svc.days, hasLength(1));
      expect(t.takeException(), isNull);
    });

    testWidgets('tombol grafik: batang lalu candle, bertahan saat ganti rentang, tabel tetap', (
      WidgetTester t,
    ) async {
      // Hari bursa terakhir tanpa transaksi asing: hanya ada candlenya.
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series(rows: _bbcaRows()..removeLast()));
      await t.pump();
      svc.days.single.complete(_day10);
      await t.pumpAndSettle();
      expect(_chart(t).showCandles, isFalse);
      expect(find.byTooltip('Grafik batang net asing'), findsOneWidget);

      await t.ensureVisible(find.byTooltip('Grafik harga dan Foreign Flow'));
      await t.tap(find.byTooltip('Grafik harga dan Foreign Flow'));
      await t.pumpAndSettle();
      expect(_chart(t).showCandles, isTrue);
      expect(_chart(t).points.where((ForeignFlowPoint p) => p.candle != null), isNotEmpty);

      await t.tap(find.text('1W'));
      await t.pumpAndSettle();
      expect(_chart(t).showCandles, isTrue);
      expect(_chart(t).points.last.date, DateTime(2026, 12, 10));

      await t.tap(find.byTooltip('Grafik batang net asing'));
      await t.pumpAndSettle();
      expect(_chart(t).showCandles, isFalse);
      expect(_chart(t).points.every((ForeignFlowPoint p) => p.candle == null), isTrue);
      expect(svc.days, hasLength(1), reason: 'tanpa permintaan ke server');
    });

    testWidgets('pilih tanggal dari tabel: rincian diminta sekali per tanggal', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t);

      expect(_rowSelected(t, '2026-12-10'), isTrue);
      expect(_rowSelected(t, '2026-12-09'), isFalse);

      await t.tap(_row('2026-12-09'));
      await t.pump();

      expect(_rowSelected(t, '2026-12-09'), isTrue);
      expect(_rowSelected(t, '2026-12-10'), isFalse);
      expect(svc.dayDates, <DateTime>[DateTime(2026, 12, 10), DateTime(2026, 12, 9)]);
      // Net langsung dari seri; rincian tanggal lama tidak ikut tampil.
      expect(_inCard('09 Dec 26'), findsOneWidget);
      expect(_inCard('Net Foreign Sell'), findsOneWidget);
      expect(_inCard('Net Foreign Buy'), findsNothing);
      expect(_inCard('Rp 51.97 B'), findsOneWidget);
      expect(find.text('Rp 454.18 B'), findsNothing);

      svc.days.last.complete(_daySell(DateTime(2026, 12, 9)));
      await t.pumpAndSettle();
      expect(_inCard('Rp 100 B'), findsOneWidget);
      expect(_inCard('Rp 151.97 B'), findsOneWidget);
      expect(_inCard('Asing 40.00%'), findsOneWidget);
      expect(_inCard('Domestik 60.00%'), findsOneWidget);
      expect(_inCard('-86 K'), findsOneWidget);
      expect(_inCard('-1.20 K'), findsOneWidget);
      expect(_inCard('5,900'), findsOneWidget);
      expect(_inCard('5,911'), findsOneWidget);

      await t.tap(_row('2026-12-10'));
      await t.pumpAndSettle();
      expect(_inCard('10 Dec 26'), findsOneWidget);
      expect(_inCard('Rp 454.18 B'), findsOneWidget);

      await t.tap(_row('2026-12-09'));
      await t.pumpAndSettle();
      expect(_inCard('Rp 151.97 B'), findsOneWidget);
      expect(svc.days, hasLength(2)); // tanggal yang sudah ada tidak diminta lagi
      expect(svc.series, hasLength(1));
    });

    testWidgets('F. Buy dan F. Sell: baris yang tampil diminta per 10 tanggal, sekali saja', (
      WidgetTester t,
    ) async {
      final _FakeStocks svc = await _loaded(t);

      // Layar tinggi: 23 baris tampil semua, diminta terbaru dulu dalam potongan 10, 10, 3.
      final List<DateTime> newest = <DateTime>[
        for (final (String day, double _) in _bbcaNet.reversed) DateTime.parse(day),
      ];
      expect(svc.bsDates, <List<DateTime>>[newest.sublist(0, 10), newest.sublist(10, 20), newest.sublist(20)]);
      // Belum dijawab: ditulis "…", bukan nol.
      expect(_inRow('2026-12-10', '…'), findsNWidgets(2));

      _answerAll(svc);
      await t.pumpAndSettle();
      expect(_inRow('2026-12-10', 'Rp 454.18 B'), findsOneWidget);
      expect(_inRow('2026-12-10', 'Rp 230.10 B'), findsOneWidget);
      expect(_inRow('2026-12-10', '+Rp 224.09 B'), findsOneWidget);
      // Datanya tidak ada: "–".
      expect(_inRow('2026-12-09', '–'), findsNWidgets(2));
      expect(_inRow('2026-12-09', '-Rp 51.97 B'), findsOneWidget);
      expect(_inRow('2026-12-08', 'Rp 100 B'), findsOneWidget);
      expect(_inRow('2026-12-08', 'Rp 200 B'), findsOneWidget);

      // Ketuk baris dan ganti rentang ke 1W: tidak ada permintaan tabel baru.
      await t.tap(_row('2026-12-08'));
      await t.pump();
      svc.days.last.complete(_daySell(DateTime(2026, 12, 8)));
      await t.pumpAndSettle();
      await t.tap(find.text('1W'));
      await t.pumpAndSettle();
      expect(svc.bsDates, hasLength(3));
      // 3M memunculkan tanggal lebih lama yang belum ada di seri ini, jadi tetap tanpa permintaan baru.
      await t.tap(find.text('3M'));
      await t.pumpAndSettle();
      expect(svc.bsDates, hasLength(3));
      expect(t.takeException(), isNull);
    });

    testWidgets('HP: hanya baris yang tampil yang diminta, sisanya sesudah digulir', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t, size: const Size(360, 800));
      final int atTop = svc.bsDates.expand((List<DateTime> d) => d).length;
      expect(atTop, lessThan(23));

      for (int i = 0; i < 8; i++) {
        await t.drag(find.byType(CustomScrollView), const Offset(0, -400));
        await t.pumpAndSettle();
      }
      final List<DateTime> all = svc.bsDates.expand((List<DateTime> d) => d).toList();
      expect(all.toSet(), hasLength(23), reason: 'semua baris akhirnya diminta');
      expect(all, hasLength(23), reason: 'tidak ada tanggal yang diminta dua kali');
      expect(svc.bsDates.every((List<DateTime> d) => d.isNotEmpty && d.length <= 10), isTrue);
      expect(t.takeException(), isNull);
    });

    testWidgets('F. Buy dan F. Sell gagal: ditulis "–", diminta lagi sesudah digulir', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t);
      for (final Completer<List<ForeignFlowDay>> c in svc.bs) {
        c.completeError(_status(503, 'x'));
      }
      await t.pumpAndSettle();
      expect(_inRow('2026-12-10', '–'), findsNWidgets(2));

      await t.drag(find.byType(CustomScrollView), const Offset(0, -100));
      await t.pumpAndSettle();
      expect(svc.bsDates, hasLength(6));
      _answerAll(svc);
      await t.pumpAndSettle();
      expect(_inRow('2026-12-10', 'Rp 454.18 B'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('tarik untuk segarkan: F. Buy dan F. Sell diminta lagi', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t);
      _answerAll(svc);
      await t.pumpAndSettle();

      await t.drag(_card, const Offset(0, 300));
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      svc.series.last.complete(_series());
      await t.pump();
      svc.days.last.complete(_day10);
      await t.pumpAndSettle();
      expect(svc.bsDates, hasLength(6));
      expect(svc.bsDates[3].first, DateTime(2026, 12, 10));
      expect(t.takeException(), isNull);
    });

    testWidgets('HP 411dp: ketiga kolom angka muat tanpa digeser', (WidgetTester t) async {
      await _loaded(t, size: const Size(411, 2400));
      final double right = 411 - 16.0; // tepi kanan isi halaman
      for (final String text in <String>['Net Foreign', 'F. Sell']) {
        final Finder f = find.text(text);
        expect(t.getTopRight(f).dx, lessThanOrEqualTo(right), reason: text);
      }
      final Finder net = _inRow('2026-12-10', '+Rp 224.09 B');
      expect(t.getTopRight(net).dx, lessThanOrEqualTo(right));
      expect(t.getSize(net).width, greaterThan(70), reason: 'tidak dikecilkan sampai sulit dibaca');
    });

    testWidgets('layar sempit: kolom angka digeser ke kanan bersama judulnya, Tanggal tetap', (
      WidgetTester t,
    ) async {
      await _loaded(t, size: const Size(320, 640));
      // Judul tabel di puncak layar, baris-baris terbaru tepat di bawahnya.
      final ScrollPosition page = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      page.jumpTo(page.pixels + t.getTopLeft(find.text('Tanggal', skipOffstage: false)).dy - 60);
      await t.pumpAndSettle();
      final Finder net = _inRow('2026-12-09', '-Rp 51.97 B');
      final Offset netBefore = t.getTopLeft(net);
      final Offset headBefore = t.getTopLeft(find.text('Net Foreign'));
      final Offset dateBefore = t.getTopLeft(find.text('Tanggal'));
      final Offset rowDateBefore = t.getTopLeft(_inRow('2026-12-09', '09 Dec 26'));
      expect(netBefore.dx + t.getSize(net).width, greaterThan(320), reason: 'Net Foreign di luar layar dulu');

      await t.drag(_row('2026-12-09'), const Offset(-200, 0)); // tengah baris = kolom angka
      await t.pumpAndSettle();

      final double moved = netBefore.dx - t.getTopLeft(net).dx;
      expect(moved, greaterThan(50));
      expect(headBefore.dx - t.getTopLeft(find.text('Net Foreign')).dx, moreOrLessEquals(moved));
      expect(t.getTopLeft(find.text('Tanggal')), dateBefore);
      expect(t.getTopLeft(_inRow('2026-12-09', '09 Dec 26')), rowDateBefore);
      expect(t.takeException(), isNull);
    });

    testWidgets('pilih tanggal jauh di bawah tabel: halaman bergulir ke kartu', (WidgetTester t) async {
      // Ukuran HP: kartu sudah tidak terlihat saat tabel terlihat.
      final _FakeStocks svc = await _loaded(t, size: const Size(360, 800));
      await t.scrollUntilVisible(
        _row('2026-11-20'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(_row('2026-11-20'));
      await t.pumpAndSettle();
      expect(_card, findsNothing);

      await t.tap(_row('2026-11-20'));
      await t.pump();
      svc.days.last.complete(_daySell(DateTime(2026, 11, 20)));
      await t.pumpAndSettle();

      expect(svc.dayDates.last, DateTime(2026, 11, 20));
      expect(_inCard('20 Nov 26'), findsOneWidget);
      final double top = t.getTopLeft(_card).dy;
      expect(top, inInclusiveRange(0, 200), reason: 'kartu di puncak layar');
      expect(t.takeException(), isNull);
    });

    testWidgets('tanggal yang sedang dimuat tidak diminta dua kali', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t);

      await t.tap(_row('2026-12-09'));
      await t.pump();
      await t.tap(_row('2026-12-10'));
      await t.pump();
      await t.tap(_row('2026-12-09'));
      await t.pump();
      expect(svc.days, hasLength(2));

      svc.days.last.complete(_daySell(DateTime(2026, 12, 9)));
      await t.pumpAndSettle();
      expect(_inCard('Rp 151.97 B'), findsOneWidget);
    });

    testWidgets('jawaban rincian yang datang belakangan tidak menimpa tanggal lain', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t);

      await t.tap(_row('2026-12-09'));
      await t.pump();
      await t.tap(_row('2026-12-08'));
      await t.pump();
      expect(svc.dayDates.sublist(1), <DateTime>[DateTime(2026, 12, 9), DateTime(2026, 12, 8)]);

      // Jawaban 9 Des tiba saat kartu sudah di 8 Des.
      svc.days[1].complete(_daySell(DateTime(2026, 12, 9)));
      await t.pump();
      expect(_inCard('08 Dec 26'), findsOneWidget);
      expect(_inCard('Rp 167.57 B'), findsOneWidget);
      expect(find.text('Rp 151.97 B'), findsNothing);

      svc.days[2].complete(_day10);
      await t.pumpAndSettle();
      expect(_inCard('Rp 454.18 B'), findsOneWidget);
    });

    testWidgets('ketuk atau tahan grafik: tanggal kartu tetap, server tidak dipanggil', (
      WidgetTester t,
    ) async {
      final _FakeStocks svc = await _loaded(t);
      final Offset center = t.getCenter(find.byType(SfCartesianChart));

      await t.tapAt(center - const Offset(0, 20));
      await t.pumpAndSettle();
      final TestGesture finger = await t.startGesture(center);
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(SfCartesianChart), matching: find.text('24 Nov 26')),
        findsOneWidget, // rincian di grafik
      );
      await finger.up();
      await t.pumpAndSettle();

      expect(svc.dayDates, <DateTime>[DateTime(2026, 12, 10)]);
      expect(_inCard('10 Dec 26'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('seri gagal (rem kuota 429): pesan server dan Coba lagi', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.completeError(_status(429, _brake));
      await t.pumpAndSettle();

      expect(find.text('Gagal memuat foreign flow'), findsOneWidget);
      expect(find.text(_brake), findsOneWidget);
      expect(find.text('Belum ada data foreign flow untuk saham ini.'), findsNothing);
      expect(_card, findsNothing);
      expect(svc.days, isEmpty);

      await t.tap(find.text('Coba lagi'));
      await t.pump();
      expect(svc.series, hasLength(2));
      // Selagi memuat ulang tombolnya hilang: tiap ketukan berarti satu permintaan lagi.
      expect(find.text('Coba lagi'), findsNothing);
      expect(find.text('Gagal memuat foreign flow'), findsNothing);
      expect(find.bySemanticsLabel('Memuat foreign flow'), findsOneWidget);

      svc.series.last.complete(_series());
      await t.pump();
      svc.days.single.complete(_day10);
      await t.pumpAndSettle();
      expect(find.text('Gagal memuat foreign flow'), findsNothing);
      expect(_inCard('Rp 224.09 B'), findsOneWidget);
      expect(_inCard('Rp 454.18 B'), findsOneWidget);
    });

    testWidgets('seri gagal (server 500): kalimat umum, bukan isi galat', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.completeError(_status(500, 'Traceback (most recent call last)'));
      await t.pumpAndSettle();

      expect(find.text('Gagal memuat foreign flow'), findsOneWidget);
      expect(find.text('Server sedang bermasalah. Coba lagi beberapa saat lagi.'), findsOneWidget);
      expect(find.textContaining('Traceback'), findsNothing);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('rincian gagal (503): net tetap tampil, Coba lagi meminta tanggal yang sama', (
      WidgetTester t,
    ) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      svc.days.single.completeError(_status(503, 'Rincian foreign flow belum bisa diambil.'));
      await t.pumpAndSettle();

      expect(_inCard('Rincian beli dan jual belum bisa dimuat.'), findsOneWidget);
      expect(_inCard('Server sedang bermasalah. Coba lagi beberapa saat lagi.'), findsOneWidget);
      expect(_inCard('Net Foreign Buy'), findsOneWidget);
      expect(_inCard('Rp 224.09 B'), findsOneWidget);
      expect(find.text('Rincian beli dan jual belum tersedia untuk tanggal ini.'), findsNothing);
      expect(find.text('Gagal memuat foreign flow'), findsNothing);
      expect(_rows, findsNWidgets(23)); // grafik dan tabel tidak ikut gagal

      await t.tap(_inCard('Coba lagi'));
      await t.pump();
      expect(svc.dayDates, <DateTime>[DateTime(2026, 12, 10), DateTime(2026, 12, 10)]);
      expect(_inCard('Rincian beli dan jual belum bisa dimuat.'), findsNothing);

      svc.days.last.complete(_day10);
      await t.pumpAndSettle();
      expect(_inCard('Rp 454.18 B'), findsOneWidget);
      expect(_inCard('Coba lagi'), findsNothing);
    });

    testWidgets('rincian gagal (rem kuota 429): kalimat rem tampil di kartu', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      svc.days.single.completeError(_status(429, _brake));
      await t.pumpAndSettle();

      expect(_inCard('Rincian beli dan jual belum bisa dimuat.'), findsOneWidget);
      expect(_inCard(_brake), findsOneWidget);
      expect(_inCard('Coba lagi'), findsOneWidget);
      expect(_inCard('Rp 224.09 B'), findsOneWidget);
    });

    testWidgets('tanggal yang rinciannya gagal diminta lagi saat dipilih ulang', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      svc.days.single.completeError(_status(503, 'x'));
      await t.pumpAndSettle();

      await t.tap(_row('2026-12-09'));
      await t.pump();
      svc.days.last.complete(_daySell(DateTime(2026, 12, 9)));
      await t.pumpAndSettle();
      // Galat 10 Des tidak terbawa ke kartu 9 Des.
      expect(_inCard('Rincian beli dan jual belum bisa dimuat.'), findsNothing);

      await t.tap(_row('2026-12-10'));
      await t.pump();
      expect(svc.dayDates, <DateTime>[
        DateTime(2026, 12, 10),
        DateTime(2026, 12, 9),
        DateTime(2026, 12, 10),
      ]);
      svc.days.last.complete(_day10);
      await t.pumpAndSettle();
      expect(_inCard('Rp 454.18 B'), findsOneWidget);
    });

    testWidgets('rincian kosong: tertulis belum tersedia, tanpa tombol', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      svc.days.single.complete(ForeignFlowDay(date: DateTime(2026, 12, 10)));
      await t.pumpAndSettle();

      expect(_inCard('Rincian beli dan jual belum tersedia untuk tanggal ini.'), findsOneWidget);
      expect(_inCard('Rp 224.09 B'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
      expect(find.text('Foreign Buy'), findsNothing);
      expect(find.descendant(of: _card, matching: find.textContaining('Asing')), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      // Tidak ada angka karangan.
      expect(_inCard('Rp 0'), findsNothing);
      expect(_inCard('0'), findsNothing);
    });

    testWidgets('rincian tanpa persen: batang dan teks persen tidak tampil', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      svc.days.single.complete(
        ForeignFlowDay(
          date: DateTime(2026, 12, 10),
          foreignBuy: 454182872500,
          foreignSell: 230096885000,
          net: 224085987500,
          netLot: 374241,
          netFreq: 7057,
          avgBuy: 5986.53,
          avgSell: 5985.34,
        ),
      );
      await t.pumpAndSettle();

      expect(_inCard('Rp 454.18 B'), findsOneWidget);
      expect(_inCard('+374.24 K'), findsOneWidget);
      expect(find.textContaining('Asing '), findsNothing);
      expect(find.textContaining('Domestik'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('seri kosong: pesan kosong, rincian tidak diminta', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series(rows: const <ForeignFlowRow>[]));
      await t.pumpAndSettle();

      expect(find.text('Belum ada data foreign flow untuk saham ini.'), findsOneWidget);
      // Jam datanya tetap tertulis, supaya jelas kapan terakhir dicek.
      expect(
        find.text('Data akhir hari, pasar reguler. Diperbarui 10 Dec 26, 19:31 WIB'),
        findsOneWidget,
      );
      expect(find.text('Gagal memuat foreign flow'), findsNothing);
      expect(_card, findsNothing);
      expect(find.byType(ForeignFlowChart), findsNothing);
      expect(svc.days, isEmpty);
      expect(t.takeException(), isNull);
    });

    testWidgets('seri dua baris: grafik dua batang dan tabel dua baris', (WidgetTester t) async {
      final List<ForeignFlowRow> two = _bbcaRows().sublist(21);
      final _FakeStocks svc = await _loaded(t, series: _series(rows: two));

      expect(_chart(t).points, hasLength(2));
      expect(_rows, findsNWidgets(2));
      expect(_inRow('2026-12-09', '-Rp 51.97 B'), findsOneWidget);
      expect(_inRow('2026-12-10', '+Rp 224.09 B'), findsOneWidget);
      expect(svc.dayDates, <DateTime>[DateTime(2026, 12, 10)]);
      expect(t.takeException(), isNull);
    });

    testWidgets('seri satu baris: grafik satu batang dan tabel satu baris', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t, series: _series(rows: _bbcaRows().sublist(22)));

      expect(_chart(t).points, hasLength(1));
      expect(_rows, findsNWidgets(1));
      expect(_inRow('2026-12-10', '+Rp 224.09 B'), findsOneWidget);
      expect(find.text('Tidak ada transaksi asing pada rentang ini.'), findsNothing);
      expect(svc.dayDates, <DateTime>[DateTime(2026, 12, 10)]);
      expect(t.takeException(), isNull);
    });

    testWidgets('baris terbaru di luar rentang: pesan rentang kosong, chip tetap bisa diketuk', (
      WidgetTester t,
    ) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(
        _series(
          rows: <ForeignFlowRow>[
            ForeignFlowRow(date: DateTime(2026, 8, 31), net: 5000000000, close: 100),
            ForeignFlowRow(date: DateTime(2026, 9, 1), net: -2000000000, close: 101),
          ],
        ),
      );
      await t.pump();
      expect(svc.dayDates, <DateTime>[DateTime(2026, 9, 1)]);
      svc.days.single.complete(_daySell(DateTime(2026, 9, 1)));
      await t.pumpAndSettle();

      // Kartu tetap menampilkan baris terbaru seluruh seri.
      expect(_inCard('01 Sep 26'), findsOneWidget);
      expect(_inCard('Net Foreign Sell'), findsOneWidget);
      expect(_inCard('Rp 2 B'), findsOneWidget);
      expect(find.text('Tidak ada transaksi asing pada rentang ini.'), findsOneWidget);
      expect(find.byType(ForeignFlowChart), findsNothing);
      expect(_rows, findsNothing);

      await t.tap(find.text('1Y'));
      await t.pumpAndSettle();
      expect(find.text('Tidak ada transaksi asing pada rentang ini.'), findsNothing);
      expect(_rows, findsNWidgets(2));
      expect(_chart(t).points, hasLength(2));
      expect(_inRow('2026-09-01', '-Rp 2 B'), findsOneWidget);

      await t.tap(find.text('3M'));
      await t.pumpAndSettle();
      expect(find.text('Tidak ada transaksi asing pada rentang ini.'), findsOneWidget);
      expect(svc.days, hasLength(1));
      expect(t.takeException(), isNull);
    });

    testWidgets('tarik untuk segarkan: seri dimuat ulang, rincian yang disimpan dikosongkan', (
      WidgetTester t,
    ) async {
      final _FakeStocks svc = await _loaded(t);
      await t.tap(_row('2026-12-09'));
      await t.pump();
      svc.days.last.complete(_daySell(DateTime(2026, 12, 9)));
      await t.pumpAndSettle();

      await t.drag(_card, const Offset(0, 300));
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      expect(svc.series, hasLength(2));
      // Isi lama tetap di layar selama memuat ulang.
      expect(_inCard('Rp 151.97 B'), findsOneWidget);
      expect(find.textContaining('Diperbarui 10 Dec 26, 19:31 WIB'), findsOneWidget);

      svc.series.last.complete(_series(asOf: DateTime.utc(2026, 12, 10, 13, 5)));
      await t.pump();
      // Tanggal terpilih dipertahankan, dan rinciannya diminta lagi.
      expect(_inCard('09 Dec 26'), findsOneWidget);
      expect(svc.dayDates.sublist(2), <DateTime>[DateTime(2026, 12, 9)]);
      expect(find.text('Rp 151.97 B'), findsNothing);
      svc.days.last.complete(_daySell(DateTime(2026, 12, 9)));
      await t.pumpAndSettle();

      expect(_inCard('Rp 151.97 B'), findsOneWidget);
      expect(find.textContaining('Diperbarui 10 Dec 26, 20:05 WIB'), findsOneWidget);
      // Rincian 10 Des yang tadi disimpan ikut dikosongkan.
      await t.tap(_row('2026-12-10'));
      await t.pump();
      expect(svc.dayDates.last, DateTime(2026, 12, 10));
      expect(svc.days, hasLength(4));
      svc.days.last.complete(_day10);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    testWidgets('tarik untuk segarkan gagal: data lama tetap tampil dengan pemberitahuan', (
      WidgetTester t,
    ) async {
      final _FakeStocks svc = await _loaded(t);

      await t.drag(_card, const Offset(0, 300));
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      svc.series.last.completeError(_status(429, _brake));
      await t.pumpAndSettle();

      expect(find.text('Gagal memperbarui. $_brake'), findsOneWidget);
      expect(find.text('Gagal memuat foreign flow'), findsNothing);
      expect(_inCard('Rp 224.09 B'), findsOneWidget);
      expect(_inCard('Rp 454.18 B'), findsOneWidget);
      expect(_rows, findsNWidgets(23));
      expect(svc.days, hasLength(1)); // rincian yang disimpan tidak dibuang, tidak diminta lagi
      expect(t.takeException(), isNull);
    });

    testWidgets('jam data ditulis dalam WIB, juga tanggalnya', (WidgetTester t) async {
      // 18:30 UTC tanggal 10 = 01:30 WIB tanggal 11.
      await _loaded(t, series: _series(asOf: DateTime.utc(2026, 12, 10, 18, 30)));

      expect(
        find.text('Data akhir hari, pasar reguler. Diperbarui 11 Dec 26, 01:30 WIB'),
        findsOneWidget,
      );
    });

    testWidgets('halaman ditutup selagi memuat: jawaban yang datang belakangan diabaikan', (
      WidgetTester t,
    ) async {
      // Halaman dibuang selagi rincian masih diminta.
      for (final bool fail in <bool>[false, true]) {
        final _FakeStocks svc = await _open(t);
        svc.series.single.complete(_series());
        await t.pump();
        // Grafik memulai animasinya lewat timer tanpa jeda: biarkan menyala sebelum halaman dibuang.
        await t.pump(const Duration(milliseconds: 1));
        expect(svc.days, hasLength(1));
        await t.pumpWidget(const SizedBox());
        if (fail) {
          svc.days.single.completeError(_status(503, 'x'));
        } else {
          svc.days.single.complete(_day10);
        }
        await t.pump();
        expect(t.takeException(), isNull, reason: 'rincian, gagal=$fail');
      }

      // Halaman dibuang selagi seri masih diminta.
      for (final bool fail in <bool>[false, true]) {
        final _FakeStocks svc = await _open(t);
        await t.pumpWidget(const SizedBox());
        if (fail) {
          svc.series.single.completeError(_status(500, 'x'));
        } else {
          svc.series.single.complete(_series());
        }
        await t.pump();
        expect(t.takeException(), isNull, reason: 'seri, gagal=$fail');
        expect(svc.days, isEmpty, reason: 'halaman sudah ditutup: rincian tidak diminta');
      }
    });

    testWidgets('jam data tidak diketahui: kaki tanpa "Diperbarui"', (WidgetTester t) async {
      await _loaded(t, series: _series(noAsOf: true));

      expect(find.text('Data akhir hari, pasar reguler.'), findsOneWidget);
      expect(find.textContaining('Diperbarui'), findsNothing);
    });

    testWidgets('layar sempit 320 dengan huruf 1,3x: tidak ada yang meluber', (WidgetTester t) async {
      final _FakeStocks svc = await _loaded(t, size: const Size(320, 640), textScale: 1.3);
      expect(t.takeException(), isNull);
      expect(_inCard('Rp 454.18 B'), findsOneWidget);
      expect(_inCard('Domestik 38.91%'), findsOneWidget);
      // Judul mengecil, bukan terpotong: kode sahamnya harus tetap terbaca.
      expect(
        t.renderObject<RenderParagraph>(find.text('Foreign Flow · BBCA')).didExceedMaxLines,
        isFalse,
      );

      // Gulir sampai habis supaya chip, grafik, dan semua baris tabel ikut dibangun.
      for (int i = 0; i < 6; i++) {
        await t.drag(find.byType(CustomScrollView), const Offset(0, -400));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'gulir ke-$i');
      }
      expect(find.textContaining('Data akhir hari, pasar reguler.'), findsOneWidget);

      // Kembali ke puncak tanpa menarik (tarikan di puncak berarti segarkan). Font uji jauh lebih
      // lebar dari font asli, jadi kartunya tinggi: gulir ke chip dulu sebelum mengetuknya.
      t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('1Y'));
      await t.pumpAndSettle();
      await t.tap(find.text('1Y'));
      await t.pumpAndSettle();
      expect(find.text('10 Dec 25 – 10 Dec 26'), findsOneWidget);
      await t.ensureVisible(find.text('1W'));
      await t.pumpAndSettle();
      await t.tap(find.text('1W'));
      await t.pumpAndSettle();
      expect(find.text('03 Dec 26 – 10 Dec 26'), findsOneWidget);
      expect(t.takeException(), isNull);
      expect(svc.series, hasLength(1));
      expect(svc.days, hasLength(1));
    });

    testWidgets('layar sempit: kartu galat tidak meluber', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t, size: const Size(320, 640), textScale: 1.3);
      svc.series.single.complete(_series());
      await t.pump();
      svc.days.single.completeError(_status(429, _brake));
      await t.pumpAndSettle();
      expect(_inCard(_brake), findsOneWidget);
      expect(_inCard('Coba lagi'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('layar sempit: halaman galat dan rincian kosong tidak meluber', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t, size: const Size(320, 640), textScale: 1.3);
      svc.series.single.completeError(_status(429, _brake));
      await t.pumpAndSettle();
      expect(find.text('Gagal memuat foreign flow'), findsOneWidget);
      expect(find.text(_brake), findsOneWidget);
      expect(t.takeException(), isNull);

      await t.tap(find.text('Coba lagi'));
      await t.pump();
      svc.series.last.complete(_series());
      await t.pump();
      svc.days.single.complete(ForeignFlowDay(date: DateTime(2026, 12, 10)));
      await t.pumpAndSettle();
      expect(_inCard('Rincian beli dan jual belum tersedia untuk tanggal ini.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    test('rute terdaftar', () {
      expect(AppRoutes.foreignFlow, '/foreign_flow');
      expect(AppRoutes.pages.containsKey(AppRoutes.foreignFlow), isTrue);
    });

    testWidgets('rute membuka halaman Foreign Flow', (WidgetTester t) async {
      late BuildContext context;
      await t.pumpWidget(Builder(builder: (BuildContext c) {
        context = c;
        return const SizedBox();
      }));
      expect(AppRoutes.pages[AppRoutes.foreignFlow]!(context), isA<ForeignFlowPage>());
    });
  });

  group('Kartu Foreign Flow', () {
    Future<void> show(WidgetTester t, ForeignFlowCard card) async {
      await t.pumpWidget(_host(card));
      await t.pump();
    }

    Color? colorOf(WidgetTester t, String text) => t.widget<Text>(_inCard(text)).style?.color;

    testWidgets('net beli hijau, net jual merah dan ditulis mutlak', (WidgetTester t) async {
      await show(
        t,
        ForeignFlowCard(
          date: DateTime(2026, 12, 10),
          net: 224085987500,
          day: _day10,
          loading: false,
          error: null,
          onRetry: () {},
        ),
      );
      expect(colorOf(t, 'Rp 224.09 B'), MarketColors.light.up);

      await show(
        t,
        ForeignFlowCard(
          date: DateTime(2026, 12, 9),
          net: -51965312500,
          day: _daySell(DateTime(2026, 12, 9)),
          loading: false,
          error: null,
          onRetry: () {},
        ),
      );
      expect(_inCard('Net Foreign Sell'), findsOneWidget);
      expect(colorOf(t, 'Rp 51.97 B'), MarketColors.light.down);
      expect(find.textContaining('-Rp'), findsNothing);
    });

    testWidgets('net nol ditulis sebagai Net Foreign Buy', (WidgetTester t) async {
      await show(
        t,
        ForeignFlowCard(
          date: DateTime(2026, 12, 10),
          net: 0,
          day: null,
          loading: false,
          error: null,
          onRetry: () {},
        ),
      );
      expect(_inCard('Net Foreign Buy'), findsOneWidget);
      expect(colorOf(t, 'Rp 0'), MarketColors.light.up);
    });

    testWidgets('batang persen: asing dan domestik sebanding dengan persennya', (WidgetTester t) async {
      await show(
        t,
        ForeignFlowCard(
          date: DateTime(2026, 12, 10),
          net: 224085987500,
          day: _day10,
          loading: false,
          error: null,
          onRetry: () {},
        ),
      );
      Finder bar(Color color) => find.descendant(
        of: _card,
        matching: find.byWidgetPredicate((Widget w) => w is ColoredBox && w.color == color),
      );
      final double foreign = t.getSize(bar(MarketColors.light.foreign)).width;
      final double local = t.getSize(bar(MarketColors.light.local)).width;
      expect(foreign / (foreign + local), closeTo(.6109, .002));
      // Asing di kiri.
      expect(
        t.getTopLeft(bar(MarketColors.light.foreign)).dx,
        lessThan(t.getTopLeft(bar(MarketColors.light.local)).dx),
      );
    });

    testWidgets('memuat: kerangka di tempat rincian, net tetap tampil', (WidgetTester t) async {
      await show(
        t,
        ForeignFlowCard(
          date: DateTime(2026, 12, 10),
          net: 224085987500,
          day: null,
          loading: true,
          error: null,
          onRetry: () {},
        ),
      );
      expect(_inCard('Rp 224.09 B'), findsOneWidget);
      expect(find.text('Foreign Buy'), findsNothing);
      expect(find.text('Coba lagi'), findsNothing);
      expect(find.bySemanticsLabel('Memuat rincian'), findsOneWidget);
    });

    testWidgets('galat: kalimatnya tampil dan Coba lagi memanggil onRetry', (WidgetTester t) async {
      int retries = 0;
      await show(
        t,
        ForeignFlowCard(
          date: DateTime(2026, 12, 10),
          net: 224085987500,
          day: null,
          loading: false,
          error: _brake,
          onRetry: () => retries++,
        ),
      );
      expect(_inCard('Rincian beli dan jual belum bisa dimuat.'), findsOneWidget);
      expect(_inCard(_brake), findsOneWidget);
      await t.tap(find.text('Coba lagi'));
      expect(retries, 1);
    });

    testWidgets('angka yang tidak ada ditulis "-", bukan nol', (WidgetTester t) async {
      await show(
        t,
        ForeignFlowCard(
          date: DateTime(2026, 12, 10),
          net: 100000000,
          day: ForeignFlowDay(
            date: DateTime(2026, 12, 10),
            foreignBuy: 100000000,
            foreignSell: 0,
            net: 100000000,
            foreignPct: 100,
            domesticPct: 0,
            netFreq: 0,
          ),
          loading: false,
          error: null,
          onRetry: () {},
        ),
      );
      expect(_inCard('Rp 100 M'), findsNWidgets(2)); // net dan Foreign Buy
      expect(_inCard('Rp 0'), findsOneWidget); // Foreign Sell memang nol
      expect(_inCard('Asing 100.00%'), findsOneWidget);
      expect(_inCard('Domestik 0.00%'), findsOneWidget);
      expect(_inCard('0'), findsOneWidget); // frekuensi nol ditulis tanpa tanda
      expect(_inCard('-'), findsNWidgets(3)); // lot dan kedua rata-rata harga tidak ada
      expect(t.takeException(), isNull);
    });

    testWidgets('persen domestik tidak dikirim: dihitung dari persen asing', (WidgetTester t) async {
      await show(
        t,
        ForeignFlowCard(
          date: DateTime(2026, 12, 10),
          net: 224085987500,
          day: ForeignFlowDay(
            date: DateTime(2026, 12, 10),
            foreignBuy: 454182872500,
            foreignSell: 230096885000,
            foreignPct: 61.09,
          ),
          loading: false,
          error: null,
          onRetry: () {},
        ),
      );
      expect(_inCard('Asing 61.09%'), findsOneWidget);
      expect(_inCard('Domestik 38.91%'), findsOneWidget);
    });
  });

  group('Kartu Foreign-Domestic', () {
    final Finder card = find.byType(ForeignDomesticCard);
    Finder inCard(String text) => find.descendant(of: card, matching: find.text(text));
    Finder segment(String label) => find.byKey(ValueKey<String>('fd-$label'));

    ForeignDomesticCard make({ForeignFlowSplit? value, ForeignFlowSplit? volume, bool showVolume = true}) =>
        ForeignDomesticCard(
          date: DateTime(2026, 12, 10),
          value: value,
          volume: volume,
          showVolume: showVolume,
          onShowVolume: (_) {},
        );
    Future<void> show(WidgetTester t, ForeignFlowSplit volume) =>
        t.pumpWidget(_host(make(volume: volume)));
    ForeignFlowDay fullDay(int d) => ForeignFlowDay(
      date: DateTime(2026, 12, d),
      foreignBuy: 1,
      foreignSell: 1,
      value: _adroValue,
      volume: _adroVolume,
    );

    testWidgets('empat nilai rupiah dan porsinya, sama dengan Stockbit', (WidgetTester t) async {
      await t.pumpWidget(_host(make(value: _adroValue, volume: _adroVolume, showVolume: false)));

      expect(inCard('Value (IDR) · 10 Dec 26'), findsOneWidget);
      for (final String text in <String>['8.42 B', '36.91 B', '90.94 B', '62.45 B', '22.81%', '77.19%']) {
        expect(inCard(text), findsOneWidget, reason: text);
      }
      expect(inCard('38.49 M'), findsNothing);
    });

    testWidgets('yang dipilih tidak ada datanya: tertulis, pilihan lain tetap bisa dibuka', (
      WidgetTester t,
    ) async {
      const ForeignFlowSplit zero = ForeignFlowSplit(foreignBuy: 0, foreignSell: 0, domesticBuy: 0, domesticSell: 0);
      for (final ForeignFlowSplit? value in <ForeignFlowSplit?>[null, zero]) {
        await t.pumpWidget(_host(make(value: value, volume: _adroVolume, showVolume: false)));
        expect(inCard('Data ini belum tersedia untuk tanggal ini.'), findsOneWidget);
        expect(inCard('Volume'), findsOneWidget);
        expect(find.textContaining('%'), findsNothing);
      }
    });

    testWidgets('empat volume dan porsinya, sama dengan Stockbit', (WidgetTester t) async {
      await show(t, _adroVolume);

      expect(inCard('Foreign-Domestic Activity'), findsOneWidget);
      expect(inCard('Volume (Shares) · 10 Dec 26'), findsOneWidget);
      for (final (String label, String value, Color color) in <(String, String, Color)>[
        ('F Buy', '3.56 M', MarketColors.light.up),
        ('F Sell', '15.62 M', MarketColors.light.down),
        ('D Buy', '38.49 M', MarketColors.light.up),
        ('D Sell', '26.43 M', MarketColors.light.down),
      ]) {
        expect(inCard(label), findsOneWidget);
        expect(t.widget<Text>(inCard(value)).style?.color, color, reason: label);
      }
      expect(inCard('22.81%'), findsOneWidget); // 19,18 dari 84,10 juta
      expect(inCard('77.19%'), findsOneWidget);
    });

    testWidgets('tinggi batang sebanding dengan volumenya, beli di atas jual', (WidgetTester t) async {
      await show(t, _adroVolume);
      double height(String label) => t.getSize(segment(label)).height;

      expect(height('F Sell') / height('D Buy'), closeTo(15.62 / 38.49, .01));
      expect(height('F Buy') / height('D Buy'), closeTo(3.56 / 38.49, .01));
      expect(height('D Sell') / height('D Buy'), closeTo(26.43 / 38.49, .01));
      for (final String side in <String>['F', 'D']) {
        expect(
          t.getRect(segment('$side Buy')).bottom,
          lessThanOrEqualTo(t.getRect(segment('$side Sell')).top),
        );
      }
      expect(
        t.getRect(segment('F Sell')).bottom,
        t.getRect(segment('D Sell')).bottom,
        reason: 'kedua batang berdiri di garis yang sama',
      );
      expect(t.getRect(segment('F Sell')).right, lessThan(t.getRect(segment('D Sell')).left));
    });

    testWidgets('sisi yang nol: ditulis 0 tanpa batang; sekecil apa pun tetap terlihat', (
      WidgetTester t,
    ) async {
      await show(
        t,
        const ForeignFlowSplit(foreignBuy: 0, foreignSell: 100, domesticBuy: 90000000, domesticSell: 89999900),
      );
      expect(inCard('0'), findsOneWidget);
      expect(segment('F Buy'), findsNothing);
      expect(t.getSize(segment('F Sell')).height, 2);
    });

    testWidgets('halaman: di bawah kartu tanggal, ikut tanggal yang dipilih', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      expect(card, findsNothing);
      svc.days.single.complete(fullDay(10));
      await t.pumpAndSettle();
      expect(inCard('Value (IDR) · 10 Dec 26'), findsOneWidget);
      expect(t.getRect(card).top, greaterThan(t.getRect(_card).bottom));
      expect(t.getRect(card).bottom, lessThan(t.getRect(find.text('Net Foreign Flow')).top));

      await t.tap(_row('2026-12-09'));
      await t.pump();
      expect(card, findsNothing, reason: 'angka tanggal lama tidak tampil di tanggal baru');
      svc.days.last.complete(_daySell(DateTime(2026, 12, 9)));
      await t.pumpAndSettle();
      expect(card, findsNothing, reason: 'server tidak mengirim pembagiannya');
    });

    testWidgets('halaman: pilihan Volume bertahan saat pindah tanggal', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      svc.days.single.complete(fullDay(10));
      await t.pumpAndSettle();

      await t.tap(inCard('Volume'));
      await t.pumpAndSettle();
      expect(inCard('Volume (Shares) · 10 Dec 26'), findsOneWidget);
      expect(inCard('38.49 M'), findsOneWidget);
      expect(svc.days, hasLength(1), reason: 'tanpa permintaan ke server');

      await t.tap(_row('2026-12-09'));
      await t.pump();
      svc.days.last.complete(fullDay(9));
      await t.pumpAndSettle();
      expect(inCard('Volume (Shares) · 09 Dec 26'), findsOneWidget);

      await t.tap(inCard('Value'));
      await t.pumpAndSettle();
      expect(inCard('Value (IDR) · 09 Dec 26'), findsOneWidget);
    });

    testWidgets('ganti tanggal: halaman tidak bergeser selagi volume dimuat', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      double chartTop() => t.getRect(find.text('Net Foreign Flow')).top;
      svc.days.single.complete(fullDay(10));
      await t.pumpAndSettle();
      final double cardHeight = t.getSize(card).height;

      await t.tap(_row('2026-12-09'));
      await t.pump();
      final double skeleton = t.getSize(find.byKey(const ValueKey<String>('fd-skeleton'))).height;
      expect(skeleton, closeTo(cardHeight, 24));
      expect(chartTop(), greaterThan(skeleton));
    });

    testWidgets('nol semua: kartu tidak tampil', (WidgetTester t) async {
      final _FakeStocks svc = await _open(t);
      svc.series.single.complete(_series());
      await t.pump();
      svc.days.single.complete(
        ForeignFlowDay(
          date: DateTime(2026, 12, 10),
          foreignBuy: 1,
          foreignSell: 1,
          volume: const ForeignFlowSplit(foreignBuy: 0, foreignSell: 0, domesticBuy: 0, domesticSell: 0),
        ),
      );
      await t.pumpAndSettle();
      expect(card, findsNothing);
    });

    testWidgets('layar sempit dengan huruf 1,3x: tidak meluber', (WidgetTester t) async {
      await t.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        _host(make(value: _adroValue, volume: _adroVolume), textScale: 1.3),
      );
      expect(t.takeException(), isNull);
      expect(inCard('38.49 M'), findsOneWidget);
    });
  });

  group('Grafik Foreign Flow', () {
    List<ForeignFlowPoint> points(List<double> nets, {bool withClose = true}) => <ForeignFlowPoint>[
      for (final (int i, double net) in nets.indexed)
        ForeignFlowPoint(
          date: DateTime(2026, 12, 7 + i),
          net: net,
          flow: net,
          close: withClose ? 6000.0 + i : null,
        ),
    ];

    /// Tiga hari: naik, harga tetap tanpa transaksi asing, dan turun. [without] = hari tanpa candle.
    List<ForeignFlowPoint> candlePoints({int? without}) => <ForeignFlowPoint>[
      for (final (int i, (double net, double flow, double open)) in <(double, double, double)>[
        (300e6, 300e6, 40),
        (0, 300e6, 50),
        (-726.8e6, -426.8e6, 70),
      ].indexed)
        ForeignFlowPoint(
          date: DateTime(2026, 12, 7 + i),
          net: net,
          flow: flow,
          candle: i == without ? null : _candle(DateTime(2026, 12, 7 + i), 50, open: open),
        ),
    ];

    /// Di atas garis nol (tengah grafik), jadi kena batang tengah yang nilainya positif.
    Offset onBar(WidgetTester t) =>
        t.getCenter(find.byType(SfCartesianChart)) - const Offset(0, 50);

    Future<void> show(WidgetTester t, List<ForeignFlowPoint> data, {bool candles = false}) async {
      await t.binding.setSurfaceSize(const Size(600, 500));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(children: <Widget>[ForeignFlowChart(points: data, showCandles: candles)]),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('legenda dan grafik tampil', (WidgetTester t) async {
      await show(t, points(<double>[-100, 300, -100]));

      expect(find.byType(SfCartesianChart), findsOneWidget);
      for (final String text in <String>['Harga', 'Net F Buy', 'Net F Sell']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('sumbu harga mengikuti harga, bukan dari nol; net berpusat di nol', (
      WidgetTester t,
    ) async {
      NumericAxis net() =>
          t.widget<SfCartesianChart>(find.byType(SfCartesianChart)).primaryYAxis as NumericAxis;
      NumericAxis price() =>
          t.widget<SfCartesianChart>(find.byType(SfCartesianChart)).axes.single as NumericAxis;

      await show(t, points(<double>[-100, 300, -100])); // harga 6000-6002
      expect((price().minimum, price().maximum, price().interval), (5999, 6003, 1));
      expect(net().maximum, closeTo(330, .01));
      expect(net().minimum, -net().maximum!);
      expect(net().interval, net().maximum! / 2);

      await show(t, points(<double>[-100, 300, -100], withClose: false));
      expect((price().isVisible, price().minimum, price().maximum), (false, null, null));
      expect(t.takeException(), isNull);
    });

    testWidgets('batang hijau untuk net beli, merah untuk net jual; garis memakai harga penutupan', (
      WidgetTester t,
    ) async {
      final List<ForeignFlowPoint> data = points(<double>[-100, 300, 0]);
      await show(t, data);

      final SfCartesianChart chart = t.widget<SfCartesianChart>(find.byType(SfCartesianChart));
      final ColumnSeries<ForeignFlowPoint, DateTime> bars = chart.series
          .whereType<ColumnSeries<ForeignFlowPoint, DateTime>>()
          .single;
      expect(bars.pointColorMapper!(data[0], 0), MarketColors.light.down);
      expect(bars.pointColorMapper!(data[1], 1), MarketColors.light.up);
      expect(bars.yValueMapper!(data[1], 1), 300);
      expect(bars.xValueMapper!(data[1], 1), DateTime(2026, 12, 8));
      expect(bars.yAxisName, isNull); // sumbu kiri: net asing

      final LineSeries<ForeignFlowPoint, DateTime> line = chart.series
          .whereType<LineSeries<ForeignFlowPoint, DateTime>>()
          .single;
      expect(line.yValueMapper!(data[1], 1), 6001);
      expect(line.yAxisName, 'price'); // sumbu kanan: harga
      expect(chart.axes.single.name, 'price');
      expect(chart.axes.single.opposedPosition, isTrue);
      expect(chart.axes.single.isVisible, isTrue);
    });

    /// Teks di kotak rincian (muncul selama grafik ditahan), dikenali dari tanggalnya.
    Future<TestGesture> hold(WidgetTester t, Offset at) async {
      final TestGesture finger = await t.startGesture(at);
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      return finger;
    }

    /// Jari diangkat, lalu ditunggu sampai rinciannya hilang.
    Future<void> release(WidgetTester t, TestGesture finger) async {
      await finger.up();
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
    }

    bool lineShown(WidgetTester t) => t
        .widget<SfCartesianChart>(find.byType(SfCartesianChart))
        .trackballBehavior!
        .chartPointInfo
        .isNotEmpty;

    testWidgets('1x ketuk: garis dan rincian muncul, hilang 3 detik kemudian', (WidgetTester t) async {
      await show(t, points(<double>[-100, 300, -100]));
      expect(lineShown(t), isFalse);

      await t.tapAt(onBar(t));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('08 Dec 26'), findsOneWidget);
      expect(lineShown(t), isTrue);

      // Ketukan kedua: hitungannya mulai lagi.
      await t.pump(const Duration(seconds: 2));
      await t.tapAt(onBar(t) + const Offset(150, 0));
      await t.pump(const Duration(seconds: 2));
      expect(find.text('08 Dec 26'), findsNothing);
      expect(find.text('09 Dec 26'), findsOneWidget);

      await t.pump(const Duration(milliseconds: 1100));
      await t.pumpAndSettle();
      expect(find.text('09 Dec 26'), findsNothing);
      expect(lineShown(t), isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('garisnya tepat di jari: ketuk dan geser sama dengan tahan', (WidgetTester t) async {
      await show(t, points(<double>[for (int i = 0; i < 20; i++) 300e6]));
      double lineX(WidgetTester t) {
        final TrackballBehavior tracker = t
            .widget<SfCartesianChart>(find.byType(SfCartesianChart))
            .trackballBehavior!;
        return tracker.parentBox!.localToGlobal(Offset(tracker.chartPointInfo.first.xPosition!, 0)).dx;
      }

      // Lebar satu hari sekitar 25 px, jadi garisnya paling jauh setengahnya dari jari.
      final double y = onBar(t).dy;
      for (final double x in <double>[120, 300, 480]) {
        await t.tapAt(Offset(x, y));
        await t.pump(const Duration(milliseconds: 100));
        expect(lineX(t), closeTo(x, 14), reason: 'ketuk di $x');

        final TestGesture finger = await t.startGesture(Offset(x, y));
        await finger.moveBy(const Offset(40, 0));
        await t.pump(const Duration(milliseconds: 16));
        await finger.moveBy(const Offset(10, 0));
        await t.pump(const Duration(milliseconds: 100));
        expect(lineX(t), closeTo(x + 50, 14), reason: 'geser ke ${x + 50}');
        await release(t, finger);
      }
    });

    testWidgets('geser kanan-kiri tanpa menahan: garis dan rincian ikut jari', (WidgetTester t) async {
      await show(t, points(<double>[-100, 300, -100]));
      await t.tapAt(onBar(t)); // hitungan 3 detik dari ketukan ini tidak berlaku lagi
      await t.pump(const Duration(seconds: 1));
      final TestGesture finger = await t.startGesture(onBar(t));
      for (final double dx in <double>[30, 60, 60]) {
        await finger.moveBy(Offset(dx, 0));
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('09 Dec 26'), findsOneWidget);
      expect(lineShown(t), isTrue);

      for (final double dx in <double>[-60, -60, -60, -60, -60]) {
        await finger.moveBy(Offset(dx, 0));
        await t.pump(const Duration(milliseconds: 16));
        expect(lineShown(t), isTrue);
      }
      expect(find.text('07 Dec 26'), findsOneWidget);

      // Jari diam lama: tetap tampil selama masih menempel.
      await t.pump(const Duration(seconds: 5));
      expect(lineShown(t), isTrue);

      await release(t, finger);
      expect(find.text('07 Dec 26'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('ketuk lalu grafik digambar ulang: garis dan rincian hilang bersama', (
      WidgetTester t,
    ) async {
      for (final bool candles in <bool>[false, true]) {
        await show(t, points(<double>[-100, 300, -100]));
        await t.tapAt(onBar(t));
        await t.pump(const Duration(milliseconds: 100));
        expect(find.text('08 Dec 26'), findsOneWidget);

        await show(t, candles ? candlePoints() : points(<double>[-100, 300, -100]), candles: candles);
        expect(find.text('08 Dec 26'), findsNothing);
        expect(lineShown(t), isFalse);
        expect(t.takeException(), isNull);
      }
    });

    testWidgets('tahan grafik: rincian tanggal itu muncul, ikut digeser, hilang sesudah dilepas', (
      WidgetTester t,
    ) async {
      await show(t, points(<double>[-100, 224085987500, -51965312500]));
      expect(find.text('Net F Buy'), findsOneWidget); // legenda

      final TestGesture finger = await hold(t, onBar(t));
      expect(find.text('08 Dec 26'), findsOneWidget);
      expect(find.text('Harga'), findsNWidgets(2)); // legenda dan rincian
      expect(find.text('6,001'), findsOneWidget);
      expect(find.text('Net F Buy'), findsNWidgets(2));
      expect(find.text('224.09 B'), findsOneWidget);

      await finger.moveBy(const Offset(150, 0));
      await t.pumpAndSettle();
      expect(find.text('08 Dec 26'), findsNothing);
      expect(find.text('09 Dec 26'), findsOneWidget);
      expect(find.text('6,002'), findsOneWidget);
      expect(find.text('Net F Sell'), findsNWidgets(2));
      expect(find.text('-51.97 B'), findsOneWidget);

      await release(t, finger);
      expect(find.text('09 Dec 26'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('kotak rincian selalu di atas grafik dan tidak keluar dari tepinya', (
      WidgetTester t,
    ) async {
      await show(t, points(<double>[-100, 300, -100]));
      final Rect chart = t.getRect(find.byType(SfCartesianChart));
      final Set<double> tops = <double>{};
      for (final (double dx, String date) in <(double, String)>[
        (60, '07 Dec 26'),
        (300, '08 Dec 26'),
        (520, '09 Dec 26'),
      ]) {
        final TestGesture finger = await hold(t, Offset(chart.left + dx, chart.center.dy));
        final Rect box = t.getRect(
          find.ancestor(of: find.text(date), matching: find.byType(Container)).first,
        );
        expect(chart.contains(box.topLeft) && chart.contains(box.bottomRight), isTrue, reason: '$date $box');
        tops.add(box.top);
        await release(t, finger);
      }
      expect(tops, hasLength(1));
      expect(tops.single, lessThan(chart.top + 30));
    });

    testWidgets('tahan hari tanpa harga penutupan: baris harga tidak ditulis', (WidgetTester t) async {
      await show(t, points(<double>[-100, 300, -100], withClose: false));
      final TestGesture finger = await hold(t, onBar(t));
      expect(find.text('08 Dec 26'), findsOneWidget);
      expect(find.text('Harga'), findsOneWidget); // legenda saja
      await release(t, finger);
      expect(t.takeException(), isNull);
    });

    testWidgets('gulir di atas grafik: rincian tidak muncul', (WidgetTester t) async {
      await show(t, points(<double>[-100, 300, -100]));
      final TestGesture finger = await t.startGesture(onBar(t));
      for (int i = 0; i < 4; i++) {
        await finger.moveBy(const Offset(2, 30));
        await t.pump(const Duration(milliseconds: 16));
        expect(find.text('08 Dec 26'), findsNothing);
      }
      await finger.up();
      await t.pumpAndSettle();
      expect(find.text('08 Dec 26'), findsNothing);
      expect(lineShown(t), isFalse);
    });

    testWidgets('candle: harga di sumbu kanan, garis Foreign Flow di sumbu kiri', (WidgetTester t) async {
      final List<ForeignFlowPoint> data = candlePoints();
      await show(t, data, candles: true);

      final SfCartesianChart chart = t.widget<SfCartesianChart>(find.byType(SfCartesianChart));
      expect(chart.series, hasLength(2));
      final CandleSeries<ForeignFlowPoint, DateTime> candles =
          chart.series.first as CandleSeries<ForeignFlowPoint, DateTime>;
      expect(candles.yAxisName, 'price');
      expect(candles.openValueMapper!(data[0], 0), 40);
      expect(candles.highValueMapper!(data[0], 0), 100);
      expect(candles.lowValueMapper!(data[0], 0), -25);
      expect(candles.closeValueMapper!(data[0], 0), 50);
      expect(
        <Color?>[for (int i = 0; i < 3; i++) candles.pointColorMapper!(data[i], i)],
        <Color>[MarketColors.light.up, MarketColors.light.up, MarketColors.light.down],
      );
      final LineSeries<ForeignFlowPoint, DateTime> line =
          chart.series.last as LineSeries<ForeignFlowPoint, DateTime>;
      expect(line.yAxisName, isNull);
      expect(<num?>[for (int i = 0; i < 3; i++) line.yValueMapper!(data[i], i)], <num>[300e6, 300e6, -426.8e6]);

      expect((chart.primaryYAxis as NumericAxis).maximum, closeTo(469.48e6, 1));
      expect(find.text('Harga'), findsOneWidget);
      expect(find.text('Foreign Flow'), findsOneWidget);
      expect(find.text('Net F Buy'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('candle ditahan: tanggal, harga, dan Foreign Flow hari itu', (WidgetTester t) async {
      await show(t, candlePoints(), candles: true);
      final TestGesture finger = await hold(t, onBar(t));
      expect(find.text('08 Dec 26'), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      expect(find.text('300 M'), findsOneWidget);

      await finger.moveBy(const Offset(150, 0));
      await t.pumpAndSettle();
      expect(find.text('09 Dec 26'), findsOneWidget);
      expect(find.text('-426.80 M'), findsOneWidget);
      await release(t, finger);
      expect(find.text('09 Dec 26'), findsNothing);
    });

    testWidgets('candle: hari tanpa candle dan ganti bentuk grafik tidak melempar galat', (
      WidgetTester t,
    ) async {
      for (final int? without in <int?>[0, 1, 2]) {
        await show(t, candlePoints(without: without), candles: true);
        expect(t.takeException(), isNull);
        await show(t, candlePoints(without: without));
        expect(t.takeException(), isNull);
      }
      await show(t, candlePoints(without: 1), candles: true);
      final TestGesture finger = await hold(t, onBar(t));
      expect(find.text('08 Dec 26'), findsOneWidget);
      expect(find.text('Harga'), findsOneWidget); // legenda saja
      expect(find.text('Foreign Flow'), findsNWidgets(2));
      await release(t, finger);

      await show(t, points(<double>[-100, 300, -100], withClose: false), candles: true);
      expect(t.takeException(), isNull);
    });

    testWidgets('satu titik dan titik tanpa harga penutupan tidak melempar galat', (WidgetTester t) async {
      await show(t, points(<double>[250], withClose: false));
      expect(t.takeException(), isNull);

      await show(t, points(<double>[-5, -7], withClose: false));
      expect(t.takeException(), isNull);
      // Tidak ada harga sama sekali: sumbu harga di kanan ikut disembunyikan.
      expect(
        t.widget<SfCartesianChart>(find.byType(SfCartesianChart)).axes.single.isVisible,
        isFalse,
      );
    });
  });
}
