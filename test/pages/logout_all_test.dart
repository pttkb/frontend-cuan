import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/pages/menu/settings_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:cuan_app/styles/theme_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeStorage extends TokenStorage {
  String? access = 'a1';
  String? refresh = 'r1';

  @override
  Future<String?> getAccess() async => access;

  @override
  Future<String?> getRefresh() async => refresh;

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
  }
}

/// Server tiruan: /users/me selalu berhasil, logout sesuai [logoutStatus].
class _Server implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  int logoutStatus = 200;
  int logoutAllStatus = 200;
  Completer<void>? hangLogout;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    ResponseBody reply(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
    switch (options.path) {
      case '/auth/logout':
        if (hangLogout != null) await hangLogout!.future;
        return reply(logoutStatus, {'message': 'ok'});
      case '/auth/logout-all':
        return reply(
          logoutAllStatus,
          logoutAllStatus == 200
              ? {'message': 'ok', 'revoked_sessions': 2}
              : {'detail': 'Traceback mentah'},
        );
      default:
        return reply(200, {
          'name': 'Albert',
          'email': 'a@b.c',
          'role': 'user',
          'is_member': false,
        });
    }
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

({_FakeStorage storage, _Server server, AuthService service}) _env() {
  final storage = _FakeStorage();
  final server = _Server();
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))
    ..httpClientAdapter = server;
  return (
    storage: storage,
    server: server,
    service: AuthService.withDio(dio, storage),
  );
}

Iterable<String> _paths(_Server s) => s.calls.map((c) => c.path);

void main() {
  group('AuthService.logout (HP ini)', () {
    test(
      'mencabut sesi di server dengan refresh token, lalu hapus token',
      () async {
        final e = _env();
        await e.service.logout();
        final call = e.server.calls.singleWhere(
          (c) => c.path == '/auth/logout',
        );
        expect(call.data, {'Refresh_token': 'r1'});
        expect(e.storage.refresh, isNull);
        expect(e.storage.access, isNull);
      },
    );

    test('server gagal: token di HP tetap dihapus', () async {
      final e = _env()..server.logoutStatus = 500;
      await e.service.logout();
      expect(e.storage.refresh, isNull);
    });

    test(
      'server tidak menjawab: setelah batas waktu token tetap dihapus',
      () async {
        final e = _env()..server.hangLogout = Completer<void>();
        await e.service.logout(timeout: const Duration(milliseconds: 50));
        expect(e.storage.refresh, isNull);
        e.server.hangLogout!.complete();
      },
    );

    test('waitForServer false: selesai begitu token di HP terhapus, server '
        'tetap diberi tahu di belakang', () async {
      final e = _env()..server.hangLogout = Completer<void>();
      await e.service.logout(waitForServer: false);
      expect(e.storage.refresh, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(_paths(e.server), contains('/auth/logout'));
      e.server.hangLogout!.complete();
    });

    test('belum ada refresh token: tidak memanggil server', () async {
      final e = _env()..storage.refresh = '';
      await e.service.logout();
      expect(_paths(e.server), isNot(contains('/auth/logout')));
      expect(e.storage.access, isNull);
    });
  });

  group('Keluar dari semua perangkat (Settings)', () {
    Future<({_FakeStorage storage, _Server server, _FakeQris qris})> open(
      WidgetTester t,
    ) async {
      await t.binding.setSurfaceSize(const Size(500, 1800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final e = _env();
      final auth = AuthProvider(e.storage, authService: e.service);
      await t.runAsync(auth.bootstrap);
      final qris = _FakeQris();
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(
              value: ThemeController(ThemeMode.light),
            ),
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider<QrisProvider>.value(value: qris),
          ],
          child: MaterialApp(
            home: const SettingsPage(),
            routes: {
              AppRoutes.launch: (_) =>
                  const Scaffold(body: Text('HALAMAN AWAL')),
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      return (storage: e.storage, server: e.server, qris: qris);
    }

    testWidgets('Keluar (HP ini): server tidak menjawab, user tetap langsung '
        'ke halaman awal', (t) async {
      final e = await open(t);
      e.server.hangLogout = Completer<void>();
      await t.tap(find.text('Keluar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Keluar').last);
      await t.pumpAndSettle();
      expect(find.text('HALAMAN AWAL'), findsOneWidget);
      expect(e.storage.refresh, isNull);
      expect(_paths(e.server), contains('/auth/logout'));
      // server akhirnya menjawab di belakang, tanpa galat
      e.server.hangLogout!.complete();
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('Batal: tidak ada yang berubah', (t) async {
      final e = await open(t);
      await t.tap(find.text('Keluar dari semua perangkat'));
      await t.pumpAndSettle();
      expect(find.text('Keluar dari semua perangkat?'), findsOneWidget);
      await t.tap(find.text('Batal'));
      await t.pumpAndSettle();
      expect(find.text('Keluar dari semua perangkat?'), findsNothing);
      expect(_paths(e.server), isNot(contains('/auth/logout-all')));
      expect(e.storage.refresh, 'r1');
    });

    testWidgets('berhasil: semua sesi dicabut, ke halaman awal', (t) async {
      final e = await open(t);
      await t.tap(find.text('Keluar dari semua perangkat'));
      await t.pumpAndSettle();
      await t.tap(find.text('Keluar dari semua'));
      await t.pumpAndSettle();
      expect(_paths(e.server), contains('/auth/logout-all'));
      expect(find.text('HALAMAN AWAL'), findsOneWidget);
      expect(e.storage.refresh, isNull);
      expect(e.qris.resetCalled, isTrue);
    });

    testWidgets('gagal: pesan di lembar, tetap masuk, bisa Batal', (t) async {
      final e = await open(t);
      e.server.logoutAllStatus = 500;
      await t.tap(find.text('Keluar dari semua perangkat'));
      await t.pumpAndSettle();
      await t.tap(find.text('Keluar dari semua'));
      await t.pumpAndSettle();
      expect(find.text('Keluar dari semua perangkat?'), findsOneWidget);
      expect(find.textContaining('Server sedang bermasalah'), findsOneWidget);
      expect(find.text('HALAMAN AWAL'), findsNothing);
      expect(e.storage.refresh, 'r1');
      expect(e.qris.resetCalled, isFalse);
      await t.tap(find.text('Batal'));
      await t.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
    });
  });
}
