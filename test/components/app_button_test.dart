import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: Center(child: SizedBox(width: 300, child: child)),
      ),
    );

void main() {
  testWidgets('ditekan memanggil onPressed', (t) async {
    var taps = 0;
    await t.pumpWidget(
      _wrap(AppButton(label: 'Masuk', onPressed: () => taps++)),
    );
    await t.tap(find.text('Masuk'));
    expect(taps, 1);
  });

  testWidgets('loading: spinner + teks loading, tekan diabaikan', (t) async {
    var taps = 0;
    await t.pumpWidget(
      _wrap(
        AppButton(
          label: 'Masuk',
          loadingLabel: 'Memeriksa…',
          loading: true,
          onPressed: () => taps++,
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(CuanSpinner), findsOneWidget);
    expect(find.text('Memeriksa…'), findsOneWidget);
    expect(find.text('Masuk'), findsNothing);

    await t.tap(find.byType(AppButton));
    await t.tap(find.byType(AppButton));
    expect(taps, 0);
  });

  testWidgets('loading tanpa loadingLabel: label tetap tampil', (t) async {
    await t.pumpWidget(
      _wrap(AppButton(label: 'Kirim', loading: true, onPressed: () {})),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Kirim'), findsOneWidget);
    expect(find.byType(CuanSpinner), findsOneWidget);
  });

  testWidgets('semantics: tombol, label, status aktif', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_wrap(AppButton(label: 'Masuk', onPressed: () {})));
    expect(
      t.getSemantics(find.byType(AppButton)),
      matchesSemantics(
        label: 'Masuk',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );

    await t.pumpWidget(
      _wrap(
        AppButton(
          label: 'Masuk',
          loadingLabel: 'Memeriksa…',
          loading: true,
          onPressed: () {},
        ),
      ),
    );
    final node = t.getSemantics(find.byType(AppButton));
    expect(node.label, 'Memeriksa…, sedang diproses');
    expect(node.flagsCollection.isEnabled, isNot(true));
    handle.dispose();
  });

  testWidgets('tinggi minimal 48 dp', (t) async {
    await t.pumpWidget(
      _wrap(AppButton(label: 'Kecil', height: 30, onPressed: () {})),
    );
    expect(t.getSize(find.byType(InkWell)).height, 48);
  });

  testWidgets('nonaktif: teks tetap terbaca di mode terang dan gelap', (
    t,
  ) async {
    for (final b in Brightness.values) {
      await t.pumpWidget(
        _wrap(const AppButton(label: 'Daftar', onPressed: null), brightness: b),
      );
      final text = t.widget<Text>(find.text('Daftar'));
      final cs = Theme.of(t.element(find.text('Daftar'))).colorScheme;
      // Latar tombol nonaktif = onSurface tipis di atas permukaan.
      final bg = Color.alphaBlend(
        cs.onSurface.withValues(alpha: b == Brightness.light ? .10 : .14),
        cs.surface,
      );
      final fg = Color.alphaBlend(text.style!.color!, cs.surface);
      // Kontras teks nonaktif ≥ 3:1 (dulu putih di atas abu terang ±1,3:1).
      final l1 = fg.computeLuminance(), l2 = bg.computeLuminance();
      final ratio =
          (l1 > l2 ? l1 + .05 : l2 + .05) / (l1 > l2 ? l2 + .05 : l1 + .05);
      expect(ratio, greaterThan(3), reason: '$b');
    }
  });

  testWidgets('primary di mode gelap tetap berisi teal (bukan bertepi)', (
    t,
  ) async {
    await t.pumpWidget(
      _wrap(
        AppButton(label: 'Masuk', onPressed: () {}),
        brightness: Brightness.dark,
      ),
    );
    final text = t.widget<Text>(find.text('Masuk'));
    expect(text.style!.color, Colors.white);
  });
}
