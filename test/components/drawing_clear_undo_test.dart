import 'package:cuan_app/components/drawing_tools.dart';
import 'package:cuan_app/controllers/chart_drawings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<String, dynamic> _line = <String, dynamic>{'id': 'h1', 'price': 1000.0};

void main() {
  late ChartDrawingsController controller;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    controller = ChartDrawingsController()
      ..setHorizontalLines(<Map<String, dynamic>>[_line])
      ..setToolbarVisible(true);
  });

  tearDown(() => controller.dispose());

  Future<void> pumpToolbar(WidgetTester t) => t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SizedBox.expand(child: FloatingDrawingToolbar(controller: controller)),
    ),
  ));

  testWidgets('hapus semua dari toolbar -> SnackBar, Urungkan memulihkan', (t) async {
    await pumpToolbar(t);
    await t.tap(find.byTooltip('Hapus Semua Garis'));
    await t.pump();
    expect(controller.hasDrawings, isFalse);
    expect(find.text('Semua garis dihapus'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 750)); // animasi masuk SnackBar

    await t.tap(find.text('Urungkan'));
    await t.pump();
    expect(controller.horizontalLines, <Map<String, dynamic>>[_line]);
  });

  testWidgets('SnackBar hilang sendiri sekitar 5 detik', (t) async {
    await pumpToolbar(t);
    await t.tap(find.byTooltip('Hapus Semua Garis'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 750)); // animasi masuk
    await t.pump(const Duration(seconds: 5));
    await t.pump(const Duration(milliseconds: 750)); // animasi keluar
    expect(find.text('Semua garis dihapus'), findsNothing);
    expect(controller.hasDrawings, isFalse);
  });

  testWidgets('area sentuh tombol hapus berjarak minimal 12 dp dari tombol tutup', (t) async {
    await pumpToolbar(t);
    Rect button(String tooltip) => t.getRect(
      find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)).first,
    );
    final Rect delete = button('Hapus Semua Garis');
    final Rect close = button('Tutup Toolbar');
    expect(close.left - delete.right, greaterThanOrEqualTo(12));
  });

  testWidgets('Hapus Garis di lembar alat gambar juga bisa diurungkan', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => DrawingToolsSheet.show(context: context, controller: controller),
            child: const Text('buka'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hapus Garis'));
    await t.pumpAndSettle();
    expect(controller.hasDrawings, isFalse);
    expect(find.text('Semua garis dihapus'), findsOneWidget);
    await t.tap(find.text('Urungkan'));
    await t.pump();
    expect(controller.horizontalLines, <Map<String, dynamic>>[_line]);
  });
}
