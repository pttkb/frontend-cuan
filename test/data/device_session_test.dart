import 'dart:convert';
import 'dart:typed_data';

import 'package:cuan_app/data/core/session_events.dart';
import 'package:cuan_app/data/core/token_refresher.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeStorage extends TokenStorage {
  String? access = 'a1';
  String? refresh = 'r1';
  String? device = 'abcdef0123456789abcdef0123456789';

  @override
  Future<void> saveTokens({
    required String access,
    required String refresh,
  }) async {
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

  @override
  Future<String?> deviceId() async => device;
}

/// Server tiruan: membalas sesuai [handler], mencatat request dan isi storage
/// saat request diterima.
class _Server implements HttpClientAdapter {
  _Server(this.storage, this.handler);
  final _FakeStorage storage;
  final ResponseBody Function(RequestOptions o) handler;
  final calls = <RequestOptions>[];
  final refreshAtCall = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    refreshAtCall.add(storage.refresh);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body, {Map<String, String>? headers}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        for (final e in (headers ?? const {}).entries) e.key: [e.value],
      },
    );

void main() {
  group('ID device saat login', () {
    test('verifyOtp mengirim device_id dari storage', () async {
      final s = _FakeStorage();
      final server = _Server(
        s,
        (_) => _json(200, {
          'Access_token': 'a2',
          'Refresh_token': 'r2',
          'expires_in': 3600,
        }),
      );
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = server;
      await AuthService.withDio(
        dio,
        s,
      ).verifyOtp(challengeId: 'c1', code: '123456');
      expect(server.calls.single.data, {
        'challenge_id': 'c1',
        'code': '123456',
        'device_id': s.device,
      });
      expect(s.refresh, 'r2');
    });

    test(
      'ID device tidak tersedia: login tetap jalan tanpa device_id',
      () async {
        final s = _FakeStorage()..device = null;
        final server = _Server(
          s,
          (_) => _json(200, {
            'Access_token': 'a2',
            'Refresh_token': 'r2',
            'expires_in': 3600,
          }),
        );
        final dio = Dio(BaseOptions(baseUrl: 'http://test'))
          ..httpClientAdapter = server;
        await AuthService.withDio(
          dio,
          s,
        ).verifyOtp(challengeId: 'c1', code: '123456');
        expect(
          (server.calls.single.data as Map).containsKey('device_id'),
          isFalse,
        );
      },
    );

    test('Keluar: token di HP dihapus sebelum server dihubungi', () async {
      final s = _FakeStorage();
      final server = _Server(s, (_) => _json(200, {'message': 'ok'}));
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = server;
      await AuthService.withDio(dio, s).logout();
      expect(server.calls.single.data, {'Refresh_token': 'r1'});
      expect(server.refreshAtCall.single, isNull);
    });
  });

  group('TokenRefresher: sesi dicabut server', () {
    Future<List<SessionEnded>> refreshWith(
      int status, {
      String? reason,
      _FakeStorage? storage,
    }) async {
      final s = storage ?? _FakeStorage();
      final events = <SessionEnded>[];
      final sub = SessionEvents.stream.listen(events.add);
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = _Server(
          s,
          (_) => _json(status, {
            'detail': 'x',
          }, headers: reason == null ? null : {'x-session-ended': reason}),
        );
      final got = await TokenRefresher.refresh(s, client: dio);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(got, isNull);
      return events;
    }

    test(
      'dikeluarkan karena batas device: token dihapus + event device_limit',
      () async {
        final s = _FakeStorage();
        final events = await refreshWith(
          401,
          reason: 'device_limit',
          storage: s,
        );
        expect(s.refresh, isNull);
        expect(events.single.reason, 'device_limit');
        expect(events.single.message, contains('perangkat lain'));
      },
    );

    test('tanpa alasan (mis. password diganti): event umum', () async {
      final events = await refreshWith(401);
      expect(events.single.reason, isNull);
      expect(events.single.title, 'Sesi berakhir');
    });

    test('keluar sendiri / login ulang di HP ini: tanpa pesan', () async {
      expect(await refreshWith(401, reason: 'logout'), isEmpty);
      expect(await refreshWith(401, reason: 'relogin'), isEmpty);
    });

    test('server error (500): token tetap, tanpa pesan', () async {
      final s = _FakeStorage();
      expect(await refreshWith(500, storage: s), isEmpty);
      expect(s.refresh, 'r1');
    });
  });
}
