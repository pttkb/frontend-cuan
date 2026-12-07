import 'dart:async';

import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Future<void> Function() onRefresh) => MaterialApp(
  home: Scaffold(
    body: CuanRefresh(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: 30,
        itemBuilder: (_, i) => SizedBox(height: 60, child: Text('Baris $i')),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'tarik jauh memicu refresh, spinner tampil, lalu hilang',
    (tester) async {
      final done = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        _app(() {
          calls++;
          return done.future;
        }),
      );

      await tester.drag(find.text('Baris 1'), const Offset(0, 300));
      await tester.pump(); // jari diangkat
      await tester.pump(
        const Duration(milliseconds: 250),
      ); // ke posisi istirahat

      expect(calls, 1);
      expect(find.byType(CuanSpinner), findsOneWidget);
      expect(find.bySemanticsLabel('Memuat ulang'), findsOneWidget);

      done.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300)); // animasi mengecil
      expect(find.byType(CuanSpinner), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('tarik pendek tidak memicu refresh', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(() async => calls++));

    await tester.drag(find.text('Baris 1'), const Offset(0, 40));
    await tester.pumpAndSettle();

    expect(calls, 0);
    expect(find.byType(CuanSpinner), findsNothing);
  });

  testWidgets('tarik saat list tidak di puncak tidak memicu refresh', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(_app(() async => calls++));

    await tester.drag(find.text('Baris 5'), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 200));
    await tester.pumpAndSettle();

    expect(calls, 0);
  });
}
