import 'package:cuan_app/components/curve_cache.dart';
import 'package:cuan_app/components/route_settled.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'CurveCache: satu CurvedAnimation per kombinasi, dilepas di dispose',
    () {
      final parent = AnimationController(vsync: const TestVSync());
      addTearDown(parent.dispose);
      final cache = CurveCache();
      final a = cache.get(parent, Curves.easeOut);
      expect(cache.get(parent, Curves.easeOut), same(a)); // build berikutnya
      expect(cache.get(parent, Curves.easeOut, Curves.easeIn), isNot(same(a)));
      cache.dispose();
      expect(cache.get(parent, Curves.easeOut), isNot(same(a)));
      cache.dispose();
    },
  );

  testWidgets('routeSettled: menunggu transisi masuk dan transisi kembali', (
    t,
  ) async {
    late BuildContext home, detail;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            home = c;
            return const Text('HOME');
          },
        ),
      ),
    );

    var entered = false;
    Navigator.of(home).push(
      MaterialPageRoute<void>(
        builder: (c) {
          detail = c;
          return const Text('DETAIL');
        },
      ),
    );
    await t.pump();
    routeSettled(detail).then((_) => entered = true);
    await t.pump(const Duration(milliseconds: 100));
    expect(entered, isFalse); // halaman baru masih masuk
    await t.pumpAndSettle();
    expect(entered, isTrue);

    // Halaman bawah: belum diam selama halaman atas sedang kembali.
    var back = false;
    Navigator.of(detail).pop();
    routeSettled(home).then((_) => back = true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(back, isFalse);
    await t.pumpAndSettle();
    expect(back, isTrue);
  });
}
