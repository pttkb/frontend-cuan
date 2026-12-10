import 'dart:io';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/token_storage.dart';

/// Android/iOS: ping tiap 20 detik supaya koneksi yang mati diam-diam ketahuan.
///
/// Access token ikut dikirim supaya server menghitung pemakaian data ke akun ini. Harga tetap
/// datang tanpa token, jadi token yang tidak ada atau gagal dibaca tidak menggagalkan koneksi.
WebSocketChannel connectWebSocket(Uri uri, {TokenStorage? storage}) =>
    IOWebSocketChannel(_connect(uri, storage ?? TokenStorage()));

Future<WebSocket> _connect(Uri uri, TokenStorage storage) async {
  String? token;
  try {
    token = await storage.getAccess();
  } catch (_) {
    // Nilai di penyimpanan HP tidak bisa dibaca lagi: lanjut tanpa token.
  }
  final WebSocket socket = await WebSocket.connect(
    uri.toString(),
    headers: token == null || token.isEmpty
        ? null
        : <String, String>{HttpHeaders.authorizationHeader: 'Bearer $token'},
  );
  return socket..pingInterval = const Duration(seconds: 20);
}
