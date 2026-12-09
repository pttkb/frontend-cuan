import 'dart:convert';

import 'package:cuan_app/controllers/chart_drawings_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<String, dynamic> _wave = <String, dynamic>{
  'id': 'wave_1',
  'kind': 'elliottCorrection',
};

void main() {
  late ChartDrawingsController controller;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    controller = ChartDrawingsController();
  });

  tearDown(() => controller.dispose());

  test('hanya Path & Elliott Wave yang termasuk wave', () {
    expect(
      ChartDrawingTool.values.where((ChartDrawingTool t) => t.isWave),
      <ChartDrawingTool>[
        ChartDrawingTool.path,
        ChartDrawingTool.elliottImpulse,
        ChartDrawingTool.elliottCorrection,
        ChartDrawingTool.elliottTriangle,
      ],
    );
  });

  test('drawingWave hanya terisi saat tool aktif adalah wave', () {
    controller.startDrawing(ChartDrawingTool.trendline);
    expect(controller.drawingWave, isNull);

    controller.startDrawing(ChartDrawingTool.elliottImpulse);
    expect(controller.drawingWave, ChartDrawingTool.elliottImpulse);
  });

  test('wave dari chart mengakhiri mode gambar wave', () {
    controller.startDrawing(ChartDrawingTool.path);
    controller.setWaves(<Map<String, dynamic>>[_wave]);

    expect(controller.isDrawingAny, isFalse);
    expect(controller.waves, <Map<String, dynamic>>[_wave]);
    expect(controller.hasDrawings, isTrue);
  });

  test('perubahan wave tidak mengakhiri tool lain yang sedang aktif', () {
    controller.startDrawing(ChartDrawingTool.rectangle);
    controller.setWaves(<Map<String, dynamic>>[_wave]);

    expect(controller.isDrawing(ChartDrawingTool.rectangle), isTrue);
  });

  test(
    'Text dari chart mengakhiri mode gambar Text & ikut dihapus clearAll',
    () {
      const Map<String, dynamic> text = <String, dynamic>{'id': 'text_1'};
      controller.startDrawing(ChartDrawingTool.text);
      controller.setTexts(<Map<String, dynamic>>[text]);

      expect(controller.isDrawingAny, isFalse);
      expect(controller.drawingWave, isNull);
      expect(controller.texts, <Map<String, dynamic>>[text]);
      expect(controller.hasDrawings, isTrue);

      controller.clearAll();
      expect(controller.texts, isEmpty);
    },
  );

  test('clearAll ikut menghapus wave', () {
    controller.setWaves(<Map<String, dynamic>>[_wave]);
    controller.clearAll();

    expect(controller.waves, isEmpty);
    expect(controller.hasDrawings, isFalse);
  });

  group('tersimpan per simbol', () {
    const Map<String, dynamic> line = <String, dynamic>{'id': 'h1', 'price': 1000.5};
    const Map<String, dynamic> trend = <String, dynamic>{
      'id': 't1',
      'p1': <String, dynamic>{'time': 1765249200, 'price': 990.0},
      'p2': <String, dynamic>{'time': 1765335600, 'price': 1010.0},
    };

    Future<ChartDrawingsController> open(WidgetTester t, String symbol) async {
      final ChartDrawingsController c = ChartDrawingsController(symbol: symbol);
      await t.pump();
      return c;
    }

    testWidgets('gambar BBCA dimuat lagi untuk BBCA, tidak untuk TLKM', (WidgetTester t) async {
      final ChartDrawingsController a = await open(t, 'BBCA');
      a.setHorizontalLines(<Map<String, dynamic>>[line]);
      a.setTrendlines(<Map<String, dynamic>>[trend]);
      a.startDrawing(ChartDrawingTool.fibonacci);
      a.setWaves(<Map<String, dynamic>>[_wave]);
      a.setTexts(<Map<String, dynamic>>[<String, dynamic>{'id': 'x1', 'text': 'Support'}]);
      a.dispose(); // simpan yang tertunda
      await t.pump();

      final ChartDrawingsController b = await open(t, 'bbca');
      expect(b.horizontalLines, <Map<String, dynamic>>[line]);
      expect(b.trendlines, <Map<String, dynamic>>[trend]);
      expect(b.waves, <Map<String, dynamic>>[_wave]);
      expect(b.texts.single['text'], 'Support');
      expect(b.showFibonacci, isTrue);
      expect(b.isDrawingAny, isFalse, reason: 'mode gambar tidak ikut disimpan');

      final ChartDrawingsController c = await open(t, 'TLKM');
      expect(c.hasDrawings, isFalse);
      b.dispose();
      c.dispose();
    });

    testWidgets('disimpan sekitar 500 ms setelah berubah', (WidgetTester t) async {
      final ChartDrawingsController a = await open(t, 'BBCA');
      a.setHorizontalLines(<Map<String, dynamic>>[line]);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('chart.drawings.BBCA'), isNull);
      await t.pump(const Duration(milliseconds: 600));
      final Map<String, dynamic> saved =
          jsonDecode(prefs.getString('chart.drawings.BBCA')!) as Map<String, dynamic>;
      expect(saved['horizontalLines'], <dynamic>[line]);
      a.dispose();
    });

    testWidgets('clearAll lalu restore: isi kembali dan tersimpan lagi', (WidgetTester t) async {
      final ChartDrawingsController a = await open(t, 'BBCA');
      a.setHorizontalLines(<Map<String, dynamic>>[line]);
      a.startDrawing(ChartDrawingTool.fibonacci);
      final DrawingsSnapshot snap = a.clearAll();
      expect(a.hasDrawings, isFalse);
      await t.pump(const Duration(milliseconds: 600));
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('chart.drawings.BBCA'), isNull, reason: 'kosong = tidak disimpan');

      a.restore(snap);
      expect(a.horizontalLines, <Map<String, dynamic>>[line]);
      expect(a.showFibonacci, isTrue);
      await t.pump(const Duration(milliseconds: 600));
      expect(prefs.getString('chart.drawings.BBCA'), isNotNull);
      a.dispose();
      a.restore(snap); // setelah dispose (mis. Urungkan di halaman lain): tidak error
    });

    testWidgets('Urungkan setelah halaman chart ditutup: gambar tetap kembali saat dibuka lagi',
        (WidgetTester t) async {
      final ChartDrawingsController a = await open(t, 'BBCA');
      a.setHorizontalLines(<Map<String, dynamic>>[line]);
      await t.pump(const Duration(milliseconds: 600));
      final DrawingsSnapshot snap = a.clearAll();
      a.dispose(); // keluar chart sebelum SnackBar hilang: kosong tersimpan
      await t.pump();
      a.restore(snap); // "Urungkan" ditekan di halaman sebelumnya
      await t.pump();

      final ChartDrawingsController b = await open(t, 'BBCA');
      expect(b.horizontalLines, <Map<String, dynamic>>[line]);
      b.dispose();
    });

    testWidgets('gambar baru sebelum data tersimpan selesai dimuat tidak tertimpa',
        (WidgetTester t) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'chart.drawings.BBCA': jsonEncode(<String, dynamic>{
          'horizontalLines': <dynamic>[line],
        }),
      });
      final ChartDrawingsController a = ChartDrawingsController(symbol: 'BBCA');
      a.setTrendlines(<Map<String, dynamic>>[trend]); // sebelum load selesai
      await t.pump();
      expect(a.trendlines, <Map<String, dynamic>>[trend]);
      a.dispose();
    });

    testWidgets('chart melapor daftar kosong saat baru siap: data tersimpan tetap dimuat',
        (WidgetTester t) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'chart.drawings.BBCA': jsonEncode(<String, dynamic>{
          'horizontalLines': <dynamic>[line],
        }),
      });
      final ChartDrawingsController a = ChartDrawingsController(symbol: 'BBCA');
      a.setHorizontalLines(<Map<String, dynamic>>[]);
      await t.pump();
      expect(a.horizontalLines, <Map<String, dynamic>>[line]);
      a.dispose();
    });

    testWidgets('data tersimpan rusak diabaikan', (WidgetTester t) async {
      SharedPreferences.setMockInitialValues(<String, Object>{'chart.drawings.BBCA': '{rusak'});
      final ChartDrawingsController a = await open(t, 'BBCA');
      expect(a.hasDrawings, isFalse);
      a.dispose();
    });
  });
}
