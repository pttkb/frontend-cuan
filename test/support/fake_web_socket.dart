import 'dart:async';

import 'package:web_socket_channel/web_socket_channel.dart';

/// WebSocket palsu untuk tes: server dikendalikan dari tes ([accept], [failConnect],
/// [serverSend], [serverClose]); yang dikirim/ditutup app dicatat.
class FakeWebSocket implements WebSocketChannel {
  FakeWebSocket(this.uri);

  final Uri uri;
  final Completer<void> _ready = Completer<void>();
  final StreamController<dynamic> _server = StreamController<dynamic>();
  late final FakeWebSocketSink _sink = FakeWebSocketSink(this);

  /// True setelah app menutup socket ini (sink.close).
  bool get closedByClient => _sink.closed;

  /// Server menerima koneksi (`ready` selesai).
  void accept() {
    if (!_ready.isCompleted) _ready.complete();
  }

  /// Koneksi gagal dibuka.
  void failConnect([Object error = 'connection refused']) {
    if (!_ready.isCompleted) _ready.completeError(error);
    if (!_server.isClosed) {
      _server.addError(error);
      _server.close();
    }
  }

  void serverSend(String text) => _server.add(text);

  void serverClose() {
    if (!_server.isClosed) _server.close();
  }

  @override
  Future<void> get ready => _ready.future;

  @override
  Stream<dynamic> get stream => _server.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeWebSocketSink implements WebSocketSink {
  FakeWebSocketSink(this._socket);

  final FakeWebSocket _socket;
  bool closed = false;

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    closed = true;
    _socket.serverClose();
  }

  @override
  void add(dynamic data) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pengganti `WebSocketChannel.connect`: mencatat setiap koneksi yang dibuat.
class FakeConnector {
  final List<FakeWebSocket> sockets = <FakeWebSocket>[];

  FakeWebSocket get last => sockets.last;

  WebSocketChannel call(Uri uri) {
    final FakeWebSocket socket = FakeWebSocket(uri);
    sockets.add(socket);
    return socket;
  }
}
