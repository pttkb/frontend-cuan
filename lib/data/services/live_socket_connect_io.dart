import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Android/iOS: ping tiap 20 detik supaya koneksi yang mati diam-diam ketahuan.
WebSocketChannel connectWebSocket(Uri uri) =>
    IOWebSocketChannel.connect(uri, pingInterval: const Duration(seconds: 20));
