import 'dart:io';

import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/services/live_socket_connect_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _Storage extends TokenStorage {
  _Storage(this._read);

  final Future<String?> Function() _read;

  @override
  Future<String?> getAccess() => _read();
}

void main() {
  late HttpServer server;
  final List<String?> received = <String?>[];

  setUp(() async {
    received.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      received.add(request.headers.value(HttpHeaders.authorizationHeader));
      final WebSocket socket = await WebSocketTransformer.upgrade(request);
      socket.add('harga');
    });
  });

  tearDown(() => server.close(force: true));

  WebSocketChannel open(Future<String?> Function() readToken) =>
      connectWebSocket(
        Uri.parse('ws://127.0.0.1:${server.port}/ws/prices?symbols=BBCA'),
        storage: _Storage(readToken),
      );

  /// Isi header Authorization yang diterima server.
  Future<String?> authorizationOf(Future<String?> Function() readToken) async {
    final WebSocketChannel channel = open(readToken);
    expect(await channel.stream.first, 'harga');
    await channel.sink.close();
    return received.single;
  }

  test('access token ikut dikirim saat menyambung', () async {
    expect(await authorizationOf(() async => 'abc.def'), 'Bearer abc.def');
  });

  test('token tidak ditaruh di alamat (alamat tercatat di log server)', () async {
    final List<Uri> uris = <Uri>[];
    final HttpServer other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    other.listen((HttpRequest request) async {
      uris.add(request.uri);
      (await WebSocketTransformer.upgrade(request)).add('harga');
    });
    final WebSocketChannel channel = connectWebSocket(
      Uri.parse('ws://127.0.0.1:${other.port}/ws/prices?symbols=BBCA'),
      storage: _Storage(() async => 'abc.def'),
    );
    await channel.stream.first;
    await channel.sink.close();
    await other.close(force: true);
    expect(uris.single.toString(), '/ws/prices?symbols=BBCA');
  });

  for (final String? token in <String?>[null, '']) {
    test('belum login (token "$token"): tetap menyambung, tanpa token', () async {
      expect(await authorizationOf(() async => token), isNull);
    });
  }

  test('penyimpanan HP gagal dibaca: tetap menyambung, tanpa token', () async {
    expect(
      await authorizationOf(() async => throw Exception('BAD_DECRYPT')),
      isNull,
    );
  });

  test('server tidak terjangkau: galatnya sampai ke `ready`', () async {
    final int port = server.port;
    await server.close(force: true);
    final WebSocketChannel channel = connectWebSocket(
      Uri.parse('ws://127.0.0.1:$port/ws/prices?symbols=BBCA'),
      storage: _Storage(() async => 'abc.def'),
    );
    channel.stream.listen((_) {}, onError: (Object _) {});
    await expectLater(channel.ready, throwsA(anything));
  });
}
