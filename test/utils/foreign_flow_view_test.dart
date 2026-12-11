import 'package:cuan_app/data/model/foreign_flow.dart';
import 'package:cuan_app/utils/foreign_flow_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// Seri net asing BBCA 10 Nov - 10 Des 2026, hasil uji ke Invezgo (rencana 11, Data patokan).
const List<(String, double)> bbcaNet = <(String, double)>[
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

List<ForeignFlowRow> bbcaRows() => <ForeignFlowRow>[
  for (final (String day, double net) in bbcaNet) ForeignFlowRow(date: DateTime.parse(day), net: net),
];

final DateTime lastDay = DateTime(2026, 12, 10);

Map<DateTime, double> flows(List<ForeignFlowPoint> points) => <DateTime, double>{
  for (final ForeignFlowPoint p in points) p.date: p.flow,
};

void main() {
  test('1M: 23 hari bursa sejak 10 Nov, F Flow = jumlah berjalan net', () {
    final List<ForeignFlowPoint> points = foreignFlowView(bbcaRows(), ForeignFlowRange.m1, lastDay);

    expect(points, hasLength(23));
    expect(points.first.date, DateTime(2026, 11, 10));
    expect(points.first.flow, 81608110000);
    final Map<DateTime, double> flow = flows(points);
    expect(flow[DateTime(2026, 12, 4)], 2198769067500);
    expect(flow[DateTime(2026, 12, 7)], 2143215127500);
    expect(flow[DateTime(2026, 12, 8)], 2310786067500);
    expect(flow[DateTime(2026, 12, 9)], 2258820755000);
    expect(points.last.date, DateTime(2026, 12, 10));
    expect(points.last.net, 224085987500);
    expect(points.last.flow, 2482906742500);
  });

  test('1W: enam hari bursa sejak 3 Des, F Flow mulai lagi dari nol', () {
    final List<ForeignFlowPoint> points = foreignFlowView(bbcaRows(), ForeignFlowRange.w1, lastDay);

    expect(points.map((ForeignFlowPoint p) => p.date.day), <int>[3, 4, 7, 8, 9, 10]);
    expect(points.first.flow, -634165670000);
    expect(points.last.flow, -21367297500);
  });

  test('3M, YTD, 1Y memuat semua baris yang ada sejak awal rentangnya', () {
    for (final ForeignFlowRange range in <ForeignFlowRange>[
      ForeignFlowRange.m3,
      ForeignFlowRange.ytd,
      ForeignFlowRange.y1,
    ]) {
      final List<ForeignFlowPoint> points = foreignFlowView(bbcaRows(), range, lastDay);
      expect(points, hasLength(23), reason: range.label);
      expect(points.last.flow, 2482906742500, reason: range.label);
    }
  });

  test('awal rentang', () {
    DateTime start(ForeignFlowRange range, DateTime day) => foreignFlowRangeStart(range, day);

    expect(start(ForeignFlowRange.w1, lastDay), DateTime(2026, 12, 3));
    expect(start(ForeignFlowRange.m1, lastDay), DateTime(2026, 11, 10));
    expect(start(ForeignFlowRange.m3, lastDay), DateTime(2026, 9, 10));
    expect(start(ForeignFlowRange.ytd, lastDay), DateTime(2026, 1, 1));
    expect(start(ForeignFlowRange.y1, lastDay), DateTime(2025, 12, 10));
    // Minggu pertama Januari: seminggu ke belakang masuk tahun sebelumnya.
    expect(start(ForeignFlowRange.w1, DateTime(2027, 1, 4)), DateTime(2026, 12, 28));
    expect(start(ForeignFlowRange.m1, DateTime(2027, 1, 15)), DateTime(2026, 12, 15));
  });

  test('awal rentang: tanggal yang tidak ada di bulan tujuan -> hari terakhir bulan itu', () {
    expect(foreignFlowRangeStart(ForeignFlowRange.m1, DateTime(2026, 3, 31)), DateTime(2026, 2, 28));
    expect(foreignFlowRangeStart(ForeignFlowRange.m3, DateTime(2026, 5, 31)), DateTime(2026, 2, 28));
    expect(foreignFlowRangeStart(ForeignFlowRange.y1, DateTime(2028, 2, 29)), DateTime(2027, 2, 28));
  });

  test('label rentang', () {
    expect(
      ForeignFlowRange.values.map((ForeignFlowRange r) => r.label),
      <String>['1W', '1M', '3M', 'YTD', '1Y'],
    );
  });

  test('daftar kosong atau semua baris lebih tua dari awal rentang -> kosong', () {
    expect(foreignFlowView(const <ForeignFlowRow>[], ForeignFlowRange.m1, lastDay), isEmpty);
    final List<ForeignFlowRow> old = <ForeignFlowRow>[
      ForeignFlowRow(date: DateTime(2026, 9, 1), net: 5),
      ForeignFlowRow(date: DateTime(2026, 11, 9), net: 7),
    ];
    expect(foreignFlowView(old, ForeignFlowRange.m1, lastDay), isEmpty);
    expect(foreignFlowView(old, ForeignFlowRange.m3, lastDay).single.net, 7);
  });

  test('baris sesudah hari bursa terakhir tidak ikut', () {
    final List<ForeignFlowRow> rows = <ForeignFlowRow>[
      ...bbcaRows(),
      ForeignFlowRow(date: DateTime(2026, 12, 11), net: 999),
    ];
    final List<ForeignFlowPoint> points = foreignFlowView(rows, ForeignFlowRange.w1, lastDay);
    expect(points.last.date, DateTime(2026, 12, 10));
    expect(points.last.flow, -21367297500);
  });

  test('harga penutupan ikut ke titik, yang kosong tetap kosong', () {
    final List<ForeignFlowPoint> points = foreignFlowView(
      <ForeignFlowRow>[
        ForeignFlowRow(date: DateTime(2026, 12, 9), net: 1),
        ForeignFlowRow(date: DateTime(2026, 12, 10), net: 2, close: 6025),
      ],
      ForeignFlowRange.w1,
      lastDay,
    );
    expect(points.map((ForeignFlowPoint p) => p.close), <double?>[null, 6025]);
  });

  test('candle: hari tanpa transaksi asing ikut, F Flow-nya tetap; di luar rentang tidak ikut', () {
    ForeignFlowCandle candle(int month, int day) => ForeignFlowCandle(
      date: DateTime(2026, month, day),
      open: 40,
      high: 48,
      low: 38,
      close: 45.0 + day,
    );
    final List<ForeignFlowPoint> points = foreignFlowView(
      <ForeignFlowRow>[
        ForeignFlowRow(date: DateTime(2026, 12, 7), net: 5),
        ForeignFlowRow(date: DateTime(2026, 12, 8), net: 7),
      ],
      ForeignFlowRange.w1,
      lastDay,
      candles: <ForeignFlowCandle>[
        for (final int day in <int>[2, 4, 8, 9, 11]) candle(12, day),
      ],
    );
    expect(points.map((ForeignFlowPoint p) => p.date.day), <int>[4, 7, 8, 9]);
    expect(points.map((ForeignFlowPoint p) => p.net), <double>[0, 5, 7, 0]);
    expect(points.map((ForeignFlowPoint p) => p.flow), <double>[0, 5, 12, 12]);
    expect(points.map((ForeignFlowPoint p) => p.candle?.close), <double?>[49, null, 53, 54]);
  });

  group('skala sumbu grafik (sama dengan Stockbit)', () {
    List<ForeignFlowPoint> points(List<double?> closes, {List<double>? nets}) => <ForeignFlowPoint>[
      for (final (int i, double? close) in closes.indexed)
        ForeignFlowPoint(date: DateTime(2026, 11, 2 + i), net: nets?[i] ?? 0, flow: 0, close: close),
    ];

    /// Label yang ditulis Syncfusion: dari min, ditambah interval terus selama belum melewati max.
    List<double> labels(ForeignFlowScale scale) => <double>[
      for (double v = scale.min; v <= scale.max && scale.interval > 0; v += scale.interval) v,
    ];

    List<int> rounded(ForeignFlowScale? scale) => <int>[for (final double v in labels(scale!)) v.round()];

    test('harga: terendah sampai tertinggi ditambah 10% di tiap ujung, bukan dari nol', () {
      // GIAA 10 Nov - 10 Des 2026: 40-51 -> label Stockbit 39, 42, 46, 49, 52.
      expect(rounded(foreignFlowPriceScale(points(<double?>[40, 51, 45]))), <int>[39, 42, 46, 49, 52]);
      // GIAA 10 Sep - 10 Des 2026: 38-66 -> label Stockbit 35, 44, 52, 60, 69.
      expect(rounded(foreignFlowPriceScale(points(<double?>[66, 38, 45]))), <int>[35, 44, 52, 60, 69]);
    });

    test('harga: hari tanpa harga penutupan dilewati, tanpa harga sama sekali null', () {
      expect(rounded(foreignFlowPriceScale(points(<double?>[null, 40, null, 51]))), <int>[39, 42, 46, 49, 52]);
      expect(foreignFlowPriceScale(points(<double?>[null, null])), isNull);
      expect(foreignFlowPriceScale(const <ForeignFlowPoint>[]), isNull);
    });

    test('harga yang nyaris tidak bergerak: label tidak kembar dan tidak di bawah nol', () {
      expect(rounded(foreignFlowPriceScale(points(<double?>[50, 50]))), <int>[48, 49, 50, 51, 52]);
      expect(rounded(foreignFlowPriceScale(points(<double?>[50, 51]))).toSet(), hasLength(5));
      expect(rounded(foreignFlowPriceScale(points(<double?>[1, 1]))), <int>[0, 1, 2, 3, 4]);
    });

    test('net: nol tepat di tengah, batasnya nilai terbesar ditambah 10%', () {
      final ForeignFlowScale scale = foreignFlowNetScale(
        points(<double?>[40, 51, 45], nets: <double>[20e6, -450e6, 30e6]),
      );
      expect(labels(scale), hasLength(5));
      expect(labels(scale)[2], 0);
      expect(scale.max, closeTo(495e6, 1));
      expect(scale.min, -scale.max);
    });

    test('candle: harga dari titik terendah sampai tertinggi, uang dari F Flow', () {
      // GIAA 10 Nov - 10 Des 2026 di Stockbit: 37, 41, 45, 48, 52 dan +-470 M.
      final List<ForeignFlowPoint> data = <ForeignFlowPoint>[
        for (final (int day, double low, double high, double flow) in <(int, double, double, double)>[
          (1, 38, 40, 0),
          (2, 45, 51, -426.8e6),
        ])
          ForeignFlowPoint(
            date: DateTime(2026, 12, day),
            net: 1e9,
            flow: flow,
            candle: ForeignFlowCandle(
              date: DateTime(2026, 12, day),
              open: low,
              high: high,
              low: low,
              close: low,
            ),
          ),
      ];
      expect(rounded(foreignFlowPriceScale(data)), <int>[37, 41, 45, 48, 52]);
      expect(foreignFlowNetScale(data, flow: true).max, closeTo(469.48e6, 1));
    });

    test('net: semua nol tetap punya rentang', () {
      final ForeignFlowScale scale = foreignFlowNetScale(points(<double?>[40], nets: <double>[0]));
      expect(scale.max, greaterThan(scale.min));
    });

    test('lima label untuk angka apa pun: yang teratas tidak hilang karena pembulatan', () {
      for (int low = 50; low < 400; low += 7) {
        for (int high = low + 1; high < low + 300; high += 3) {
          final ForeignFlowScale price = foreignFlowPriceScale(
            points(<double?>[low.toDouble(), high.toDouble()]),
          )!;
          expect(labels(price), hasLength(5), reason: '$low-$high');
        }
      }
    });
  });
}
