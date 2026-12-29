import 'dart:convert';
import 'dart:typed_data';

import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/users_service.dart';
import 'package:cuan_app/pages/menu/edit_profile_page.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/pages/menu/profile_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Storage extends TokenStorage {
  String? access = 'a1';
  String? refresh = 'r1';

  @override
  Future<String?> getAccess() async => access;
  @override
  Future<String?> getRefresh() async => refresh;
  @override
  Future<void> clear() async => access = refresh = null;
}

/// Server tiruan /users/me: GET mengembalikan [me], PUT menyimpan ke [me].
class _Server implements HttpClientAdapter {
  Map<String, dynamic> me = {
    'name': 'Albert Wijaya',
    'username': 'albert',
    'email': 'albert@cuan.id',
    'phone': '+6281234567890',
    'birth_date': '1990-05-17',
    'birth_place': 'Surabaya',
    'domicile': null,
    'role': 'user',
    'is_member': true,
  };
  bool failGet = false;
  ({int status, String detail})? failPut;
  final puts = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    ResponseBody json(Object body, [int status = 200]) =>
        ResponseBody.fromString(
          jsonEncode(body),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
    if (o.method == 'PUT') {
      final body = Map<String, dynamic>.from(o.data as Map);
      puts.add(body);
      final f = failPut;
      if (f != null) return json({'detail': f.detail}, f.status);
      me = {...me, ...body};
      return json({'updated': true});
    }
    if (failGet) return json({'detail': 'Server error'}, 500);
    return json(me);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeQris extends ChangeNotifier implements QrisProvider {
  bool resetCalled = false;
  @override
  void reset() => resetCalled = true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Env {
  _Env() {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = server;
    auth = AuthProvider(
      storage,
      authService: AuthService.withDio(dio, storage),
      usersService: UsersService.withDio(dio),
    );
  }
  final server = _Server();
  final storage = _Storage();
  final qris = _FakeQris();
  late final AuthProvider auth;
}

Future<void> _frames(WidgetTester t, int ms) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Future<_Env> _open(WidgetTester t, {bool loadFirst = true}) async {
  t.view.physicalSize = const Size(420, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final env = _Env();
  if (loadFirst) await t.runAsync(env.auth.refreshMe);
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: env.auth),
        ChangeNotifierProvider<QrisProvider>.value(value: env.qris),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        routes: {
          '/': (_) => const ProfilePage(),
          AppRoutes.editProfile: (_) => const EditProfilePage(),
          AppRoutes.launch: (_) => const Scaffold(body: Text('LAUNCH')),
        },
      ),
    ),
  );
  await _frames(t, 600);
  return env;
}

Future<void> _openEdit(WidgetTester t) async {
  await t.tap(find.text('Ubah Profil'));
  await _frames(t, 700);
  expect(find.byType(EditProfilePage), findsOneWidget);
}

/// Tekan Simpan lalu setujui konfirmasinya.
Future<void> _saveAndConfirm(WidgetTester t) async {
  await t.tap(find.text('Simpan'));
  await _frames(t, 400);
  await t.tap(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Simpan'),
    ),
  );
}

Finder _field(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(TextFormField));

void main() {
  group('Profil', () {
    testWidgets('data tampil sebagai teks, format Indonesia', (t) async {
      await _open(t);
      expect(find.text('Albert Wijaya'), findsNWidgets(2)); // judul + baris
      expect(find.text('0812-3456-7890'), findsOneWidget);
      expect(find.text('17 Mei 1990'), findsOneWidget);
      expect(find.text('1990-05-17'), findsNothing);
      expect(find.text('Belum diisi'), findsOneWidget); // domisili kosong
      expect(find.byType(TextFormField), findsNothing); // dulu isian nonaktif
      expect(find.text('Verified Account'), findsNothing);
      expect(find.text('Member aktif'), findsOneWidget);
      expect(find.byIcon(Icons.edit), findsNothing); // pensil palsu di avatar
    });

    testWidgets('pertama dibuka: satu kerangka, tidak berkedip', (t) async {
      await _open(t, loadFirst: false);
      // _open sudah memompa 600 ms; buka ulang dan lihat frame awal.
      final env = _Env();
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: env.auth),
            ChangeNotifierProvider<QrisProvider>.value(value: env.qris),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const ProfilePage()),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 16));
        expect(find.byType(ProfileSkeleton).evaluate().length, lessThan(2));
      }
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('tarik-refresh gagal: data lama tetap, ada pesan', (t) async {
      final env = await _open(t);
      env.server.failGet = true;
      await t.fling(find.byType(ListView), const Offset(0, 500), 1500);
      await _frames(t, 1500);
      expect(find.textContaining('Gagal memperbarui'), findsOneWidget);
      expect(find.text('0812-3456-7890'), findsOneWidget);
    });

    testWidgets('gagal memuat: pesan + Coba lagi, lalu berhasil', (t) async {
      final env = _Env();
      env.server.failGet = true;
      t.view.physicalSize = const Size(420, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: env.auth),
            ChangeNotifierProvider<QrisProvider>.value(value: env.qris),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const ProfilePage()),
        ),
      );
      await _frames(t, 600);
      expect(find.text('Profil belum bisa dimuat'), findsOneWidget);

      env.server.failGet = false;
      await t.tap(find.text('Coba lagi'));
      await _frames(t, 700);
      expect(find.text('0812-3456-7890'), findsOneWidget);
    });

    testWidgets('Keluar: lembar konfirmasi, Batal tetap, Keluar ke awal', (
      t,
    ) async {
      final env = await _open(t);
      await t.tap(find.text('Keluar'));
      await _frames(t, 500);
      expect(find.text('Keluar dari akun?'), findsOneWidget);
      await t.tap(find.text('Batal'));
      await _frames(t, 500);
      expect(env.storage.refresh, 'r1');

      await t.tap(find.text('Keluar'));
      await _frames(t, 500);
      await t.tap(find.text('Keluar').last);
      await _frames(t, 800);
      expect(find.text('LAUNCH'), findsOneWidget);
      expect(env.storage.refresh, isNull);
      expect(env.qris.resetCalled, isTrue);
    });

    testWidgets('Batal ditekan dua kali sekaligus: Profil tetap terbuka', (
      t,
    ) async {
      final env = await _open(t);
      await t.tap(find.text('Keluar'));
      await _frames(t, 500);
      // Dua tap dalam frame yang sama (sebelum lembar sempat menutup).
      await t.tap(find.text('Batal'));
      await t.tap(find.text('Batal'));
      await _frames(t, 600);
      expect(find.byType(ProfilePage), findsOneWidget);
      expect(env.storage.refresh, 'r1');
    });

    testWidgets('Keluar ditekan dua kali sekaligus: tetap ke halaman awal', (
      t,
    ) async {
      final env = await _open(t);
      await t.tap(find.text('Keluar'));
      await _frames(t, 500);
      await t.tap(find.text('Keluar').last);
      await t.tap(find.text('Keluar').last);
      await _frames(t, 900);
      expect(find.text('LAUNCH'), findsOneWidget);
      expect(env.storage.refresh, isNull);
      expect(env.qris.resetCalled, isTrue);
    });
  });

  group('Ubah Profil', () {
    testWidgets('isian terisi, tanpa perubahan tombol nonaktif', (t) async {
      await _open(t);
      await _openEdit(t);
      expect(find.text('Ubah Profil'), findsOneWidget); // satu judul
      expect(find.text('17 Mei 1990'), findsOneWidget);
      expect(find.text('0812-3456-7890'), findsOneWidget);
      expect(find.text('Username belum bisa diubah dari app.'), findsOneWidget);
      expect(find.text('Input'), findsNothing);
      expect(find.text('Belum ada perubahan'), findsOneWidget);
    });

    testWidgets('simpan: hanya yang berubah dikirim, kembali + pesan', (
      t,
    ) async {
      final env = await _open(t);
      await _openEdit(t);
      await t.enterText(_field('Domisili'), 'Jakarta');
      await t.enterText(_field('Tempat Lahir'), '');
      await _frames(t, 100);
      await _saveAndConfirm(t);
      await _frames(t, 900);

      expect(env.server.puts.single, {
        'birth_place': '',
        'domicile': 'Jakarta',
      });
      expect(find.byType(ProfilePage), findsOneWidget);
      expect(find.text('Profil tersimpan.'), findsOneWidget);
      expect(find.text('Jakarta'), findsOneWidget);
    });

    testWidgets('tersimpan tapi profil gagal dimuat ulang: tetap terbarui', (
      t,
    ) async {
      final env = await _open(t);
      await _openEdit(t);
      env.server.failGet = true; // PUT berhasil, GET /users/me gagal
      await t.enterText(_field('Domisili'), 'Jakarta');
      await _frames(t, 100);
      await _saveAndConfirm(t);
      await _frames(t, 900);
      expect(find.byType(ProfilePage), findsOneWidget);
      expect(find.text('Jakarta'), findsOneWidget);
    });

    testWidgets('gagal: tetap di halaman, pesan backend, isian tidak hilang', (
      t,
    ) async {
      final env = await _open(t);
      env.server.failPut = (
        status: 422,
        detail: 'Nomor HP tidak valid. Gunakan format 08xxxxxxxxxx.',
      );
      await _openEdit(t);
      await t.enterText(_field('Domisili'), 'Bandung');
      await _frames(t, 100);
      await _saveAndConfirm(t);
      await _frames(t, 700);

      expect(find.byType(EditProfilePage), findsOneWidget);
      expect(
        find.text('Nomor HP tidak valid. Gunakan format 08xxxxxxxxxx.'),
        findsOneWidget,
      );
      expect(find.text('Bandung'), findsOneWidget);
    });

    testWidgets('nomor HP salah ditolak sebelum dikirim', (t) async {
      final env = await _open(t);
      await _openEdit(t);
      await t.enterText(_field('Nomor HP'), '12345');
      await _frames(t, 100);
      await t.tap(find.text('Simpan'));
      await _frames(t, 300);
      expect(find.text('Nomor HP tidak valid'), findsOneWidget);
      expect(env.server.puts, isEmpty);
    });

    testWidgets('kembali dengan perubahan: tanya dulu', (t) async {
      await _open(t);
      await _openEdit(t);
      await t.enterText(_field('Domisili'), 'Medan');
      await _frames(t, 100);
      await t.tap(find.byType(BackButton));
      await _frames(t, 400);
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await t.tap(find.text('Buang'));
      await _frames(t, 800);
      expect(find.byType(EditProfilePage), findsNothing);
      expect(find.text('Medan'), findsNothing);
    });
  });
}
