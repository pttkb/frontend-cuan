import 'package:cuan_app/components/next_part_button.dart';
import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget w) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(body: w),
);

void main() {
  testWidgets('ada part berikutnya: tombol berisi judulnya', (t) async {
    var next = 0;
    await t.pumpWidget(
      _wrap(
        NextPartButton(
          next: VblPlaylistVideoItem(
            videoId: 'v2',
            title: 'Membaca candlestick',
            duration: 60,
            sequence: 2,
          ),
          onNext: () => next++,
          onAllParts: () {},
        ),
      ),
    );
    await t.tap(find.text('Part berikutnya: Membaca candlestick'));
    expect(next, 1);
    expect(find.text('Ini part terakhir'), findsNothing);
  });

  testWidgets('part terakhir: keterangan + Lihat semua part', (t) async {
    var all = 0;
    await t.pumpWidget(
      _wrap(NextPartButton(next: null, onNext: () {}, onAllParts: () => all++)),
    );
    expect(find.text('Ini part terakhir'), findsOneWidget);
    await t.tap(find.text('Lihat semua part'));
    expect(all, 1);
  });
}
