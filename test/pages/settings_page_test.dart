import 'dart:io';

import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/pages/menu/settings_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/styles/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  _FakeAuth(this._current);
  MeResponse? _current;

  @override
  MeResponse? get me => _current;

  @override
  bool get loading => false;

  set current(MeResponse? v) {
    _current = v;
    notifyListeners();
  }

  @override
  Future<String?> refreshMe() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MeResponse _me({String role = 'user'}) => MeResponse(
  name: 'Tes',
  email: 'tes@example.test',
  role: role,
  isMember: false,
);

/// Opasitas efektif [f]: hasil kali semua lapisan pudar di atasnya.
double _visible(WidgetTester t, Finder f) {
  var v = 1.0;
  for (final w in t.widgetList<FadeTransition>(
    find.ancestor(of: f, matching: find.byType(FadeTransition)),
  )) {
    v *= w.opacity.value;
  }
  return v;
}

/// Maju [ms] milidetik per frame 16 ms seperti di HP. Satu `pump` panjang
/// hanya satu frame: animasi yang dimulai timer di tengahnya baru jalan di
/// frame berikutnya.
Future<void> _frames(WidgetTester t, int ms) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Widget _app(_FakeAuth auth, {bool reduce = false}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AuthProvider>.value(value: auth),
    ChangeNotifierProvider(create: (_) => ThemeController(ThemeMode.light)),
  ],
  child: MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
      child: child!,
    ),
    home: const SettingsPage(),
  ),
);

void main() {
  testWidgets('menu muncul berurutan, semua tampil dalam 400 ms', (t) async {
    await t.pumpWidget(_app(_FakeAuth(_me())));
    await _frames(t, 60);
    final profile = _visible(t, find.text('Tes'));
    final logout = _visible(t, find.text('Keluar'));
    expect(profile, greaterThan(0));
    expect(logout, lessThan(profile)); // baris bawah menyusul

    await _frames(t, 340);
    for (final label in [
      'Tes',
      'Your Profile',
      'Help',
      'Tema Mode',
      'Keluar',
    ]) {
      expect(_visible(t, find.text(label)), 1, reason: label);
    }
  });

  testWidgets('versi di bawah menu sama dengan versi APK', (t) async {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version: (\S+)\+',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);

    await t.pumpWidget(_app(_FakeAuth(_me()), reduce: true));
    await t.scrollUntilVisible(find.textContaining('Version'), 300);

    expect(find.text('Cuan – Version $version'), findsOneWidget);
  });

  testWidgets('animasi HP dimatikan: semua langsung tampil', (t) async {
    await t.pumpWidget(_app(_FakeAuth(_me()), reduce: true));
    await t.pump();
    for (final label in ['Tes', 'Your Profile', 'Keluar']) {
      expect(_visible(t, find.text(label)), 1, reason: label);
    }
  });

  testWidgets('profil termuat: "User" memudar ke nama asli', (t) async {
    final auth = _FakeAuth(null);
    await t.pumpWidget(_app(auth));
    await _frames(t, 500);
    expect(find.text('User'), findsOneWidget);

    auth.current = _me();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    // Di tengah transisi keduanya bertumpuk, sebagian terlihat.
    expect(_visible(t, find.text('User')), inExclusiveRange(0, 1));
    expect(_visible(t, find.text('Tes')), inExclusiveRange(0, 1));

    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('User'), findsNothing);
    expect(_visible(t, find.text('Tes')), 1);
    expect(find.text('tes@example.test'), findsOneWidget);
  });

  testWidgets('menu superadmin muncul belakangan tanpa mengulang animasi '
      'baris lain', (t) async {
    final auth = _FakeAuth(_me());
    await t.pumpWidget(_app(auth));
    await _frames(t, 500);

    auth.current = _me(role: 'superadmin');
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(_visible(t, find.text('Chat AI')), lessThan(1));
    expect(_visible(t, find.text('Help')), 1);

    await _frames(t, 400);
    expect(_visible(t, find.text('Chat AI')), 1);
  });

  double scaleOf(WidgetTester t, String label) => t
      .widget<AnimatedScale>(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(AnimatedScale),
        ),
      )
      .scale;

  testWidgets('menu mengecil 98% selama ditekan, kembali saat dilepas', (
    t,
  ) async {
    await t.pumpWidget(_app(_FakeAuth(_me())));
    await _frames(t, 500);

    final g = await t.startGesture(t.getCenter(find.text('Help')));
    await t.pump(const Duration(milliseconds: 200));
    expect(scaleOf(t, 'Help'), .98);
    expect(scaleOf(t, 'About'), 1);

    await g.cancel();
    await t.pump(const Duration(milliseconds: 200));
    expect(scaleOf(t, 'Help'), 1);
  });

  testWidgets('animasi HP dimatikan: menu tidak mengecil', (t) async {
    await t.pumpWidget(_app(_FakeAuth(_me()), reduce: true));
    await t.pump();
    final g = await t.startGesture(t.getCenter(find.text('Help')));
    await t.pump(const Duration(milliseconds: 200));
    expect(scaleOf(t, 'Help'), 1);
    await g.cancel();
  });
}
