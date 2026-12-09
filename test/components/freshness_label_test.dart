import 'package:cuan_app/components/freshness_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('menampilkan teks; null -> tidak ada teks', (WidgetTester tester) async {
    await tester.pumpWidget(host(FreshnessLabel(compute: (_) => 'Diperbarui 10:30 WIB')));
    expect(find.text('Diperbarui 10:30 WIB'), findsOneWidget);

    await tester.pumpWidget(host(FreshnessLabel(compute: (_) => null)));
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('menghitung ulang tiap menit walau tidak ada pesan baru',
      (WidgetTester tester) async {
    final List<DateTime> calls = <DateTime>[];
    await tester.pumpWidget(host(FreshnessLabel(compute: (DateTime now) {
      calls.add(now);
      return calls.length < 2 ? 'Diperbarui 16:15 WIB' : 'Bursa tutup · data Sel, 9 Des';
    })));
    expect(calls, hasLength(1));
    expect(calls.single.isUtc, isTrue);

    await tester.pump(const Duration(seconds: 59));
    expect(calls, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    expect(calls, hasLength(2));
    expect(find.text('Bursa tutup · data Sel, 9 Des'), findsOneWidget);

    // Timer berhenti setelah widget dibuang
    await tester.pumpWidget(host(const SizedBox()));
    await tester.pump(const Duration(minutes: 3));
    expect(calls, hasLength(2));
  });

  testWidgets('offline memakai ikon kecil', (WidgetTester tester) async {
    await tester.pumpWidget(host(FreshnessLabel(
      compute: (_) => 'Menyambung ulang…',
      offline: true,
    )));
    expect(find.text('Menyambung ulang…'), findsOneWidget);
    expect(find.byType(Icon), findsOneWidget);
  });
}
