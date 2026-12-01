import 'dart:convert';
import 'dart:typed_data';

import 'package:cuan_app/data/core/auth_interceptor.dart';
import 'package:cuan_app/data/core/token_refresher.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeStorage extends TokenStorage {
  _FakeStorage({this.access, this.refresh});
  String? access;
  String? refresh;

  @override
  Future<void> saveTokens({required String access, required String refresh}) async {
    this.access = access;
    this.refresh = refresh;
  }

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

/// null = tidak ada sinyal.
typedef _Reply = ({int status, Object? body})?;

class _Server implements HttpClientAdapter {
  _Server(this.handler);
  final _Reply Function(RequestOptions) handler;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.path);
    final r = handler(options);
    if (r == null) {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _me = (
  status: 200,
  body: {'name': 'Albert', 'email': 'a@b.c', 'role': 'user', 'is_member': true},
);

({AuthProvider auth, _FakeStorage storage, _Server server}) _setup(
  _Reply Function(RequestOptions) handler, {
  String? access = 'a1',
  String? refresh = 'r1',
}) {
  final storage = _FakeStorage(access: access, refresh: refresh);
  final server = _Server(handler);
  Dio dio() => Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
  final refreshDio = dio();
  final main = dio();
  final interceptor = AuthInterceptor(
    storage: storage,
    onRefresh: (_) => TokenRefresher.refresh(storage, client: refreshDio),
  );
  main.interceptors.add(interceptor);
  interceptor.attach(main);
  final auth = AuthProvider(storage, authService: AuthService.withDio(main, storage));
  return (auth: auth, storage: storage, server: server);
}

void main() {
  test('belum pernah login: ke halaman awal tanpa memanggil server', () async {
    final t = _setup((_) => _me, access: null, refresh: null);

    expect(await t.auth.bootstrap(), isFalse);
    expect(t.server.paths, isEmpty);
  });

  test('berhenti di tengah OTP (belum ada refresh token): belum dianggap login', () async {
    final t = _setup((_) => _me, access: 'otp-ticket', refresh: '');

    expect(await t.auth.bootstrap(), isFalse);
    expect(t.server.paths, isEmpty);
  });

  test('sesi sah: masuk dan profil terisi', () async {
    final t = _setup((_) => _me);

    expect(await t.auth.bootstrap(), isTrue);
    expect(t.auth.me?.name, 'Albert');
  });

  test('tanpa sinyal: tetap masuk, token utuh', () async {
    final t = _setup((_) => null);

    expect(await t.auth.bootstrap(), isTrue);
    expect(t.auth.me, isNull);
    expect(t.storage.refresh, 'r1');
  });

  test('server bermasalah (500): tetap masuk', () async {
    final t = _setup((_) => (status: 500, body: {'detail': 'x'}));

    expect(await t.auth.bootstrap(), isTrue);
    expect(t.storage.refresh, 'r1');
  });

  test('access token habis: ditukar otomatis dan refresh token baru disimpan', () async {
    final t = _setup((o) {
      if (o.path == '/auth/refresh') {
        return (
          status: 200,
          body: {'Access_token': 'a2', 'expires_in': 3600, 'Refresh_token': 'r2'},
        );
      }
      return o.headers['Authorization'] == 'Bearer a2'
          ? _me
          : (status: 401, body: {'detail': 'x'});
    });

    expect(await t.auth.bootstrap(), isTrue);
    expect(t.auth.me?.name, 'Albert');
    expect(t.storage.refresh, 'r2');
  });

  test('access token habis lalu sinyal putus saat menukar: tetap masuk', () async {
    final t = _setup(
      (o) => o.path == '/auth/refresh' ? null : (status: 401, body: {'detail': 'x'}),
    );

    expect(await t.auth.bootstrap(), isTrue);
    expect(t.storage.refresh, 'r1');
  });

  test('sesi ditolak server (mis. password direset): keluar dan token dihapus', () async {
    final t = _setup((_) => (status: 401, body: {'detail': 'x'}));

    expect(await t.auth.bootstrap(), isFalse);
    expect(t.storage.access, isNull);
    expect(t.storage.refresh, isNull);
  });

  test('akun dikunci (403): tidak masuk, token tidak dihapus', () async {
    final t = _setup((_) => (status: 403, body: {'detail': 'Akun terkunci'}));

    expect(await t.auth.bootstrap(), isFalse);
    expect(t.storage.refresh, 'r1');
  });

  test('logout menghapus token; dibuka lagi tidak login', () async {
    final t = _setup((_) => _me);
    await t.auth.bootstrap();

    await t.auth.logout();

    expect(t.auth.me, isNull);
    expect(t.storage.refresh, isNull);
    expect(await t.auth.bootstrap(), isFalse);
  });
}
