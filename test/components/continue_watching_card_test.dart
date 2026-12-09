import 'package:cuan_app/components/continue_watching_card.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:cuan_app/utils/playlist_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_vbl_service.dart';

ContinueTarget _target({required bool isNext}) => ContinueTarget(
  playlistId: 'pl',
  playlistTitle: 'Kelas Dasar Saham',
  video: part('v3', 3, title: 'Membaca candlestick'),
  isNext: isNext,
);

Future<void> _pump(WidgetTester t, ContinueTarget target, VoidCallback onTap) =>
    t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ContinueWatchingCard(target: target, onTap: onTap),
        ),
      ),
    );

void main() {
  testWidgets('video belum selesai: "Lanjutkan Part n · judul"', (t) async {
    var taps = 0;
    await _pump(t, _target(isNext: false), () => taps++);
    expect(find.text('Lanjutkan Part 3 · Membaca candlestick'), findsOneWidget);
    expect(find.text('Kelas Dasar Saham'), findsOneWidget);
    await t.tap(find.byType(ContinueWatchingCard));
    expect(taps, 1);
  });

  testWidgets('video terakhir selesai: "Lanjut ke Part n · judul"', (t) async {
    await _pump(t, _target(isNext: true), () {});
    expect(find.text('Lanjut ke Part 3 · Membaca candlestick'), findsOneWidget);
  });
}
