import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {bool noAnim = false}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: noAnim),
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

void main() {
  testWidgets('ukuran sesuai dan berputar tanpa error', (tester) async {
    await tester.pumpWidget(_app(const CuanSpinner(size: 40)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 170));
    }
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(CuanSpinner)), const Size(40, 40));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    expect(find.bySemanticsLabel('Memuat'), findsOneWidget);
  });

  testWidgets('varian inline 16 px di dalam tombol', (tester) async {
    await tester.pumpWidget(
      _app(const FilledButton(onPressed: null, child: CuanSpinner.inline())),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(CuanSpinner)), const Size(16, 16));
  });

  testWidgets('diam kalau animasi HP dimatikan', (tester) async {
    await tester.pumpWidget(_app(const CuanSpinner(), noAnim: true));
    expect(tester.binding.transientCallbackCount, 0);
  });
}
