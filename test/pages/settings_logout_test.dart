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

class _MeServer implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode({'name': 'Albert', 'email': 'a@b.c', 'role': 'user', 'is_member': false}),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

/// Logout ikut mengosongkan sisa invoice QRIS (`QrisProvider.reset`).
class _FakeQris extends ChangeNotifier implements QrisProvider {
  bool resetCalled = false;

  @override
  void reset() => resetCalled = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Keluar di Settings benar-benar menghapus sesi', (tester) async {
    await tester.binding.setSurfaceSize(const Size(500, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final storage = _FakeStorage();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = _MeServer();
    final auth = AuthProvider(storage, authService: AuthService.withDio(dio, storage));
    await tester.runAsync(auth.bootstrap); // profil terisi, jadi halaman tidak memuat ulang
    final qris = _FakeQris();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: ThemeController(ThemeMode.light)),
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider<QrisProvider>.value(value: qris),
        ],
        child: MaterialApp(
          home: const SettingsPage(),
          routes: {AppRoutes.launch: (_) => const Scaffold(body: Text('HALAMAN AWAL'))},
        ),
      ),
    );

    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Keluar dari akun?'), findsOneWidget);
    await tester.tap(find.text('Keluar').last); // tombol merah di lembar konfirmasi
    await tester.pumpAndSettle();

    expect(find.text('HALAMAN AWAL'), findsOneWidget);
    expect(storage.access, isNull);
    expect(storage.refresh, isNull);
    expect(auth.me, isNull);
    expect(qris.resetCalled, isTrue);
  });
}
