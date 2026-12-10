import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'live_socket_connect_stub.dart'
    if (dart.library.io) 'live_socket_connect_io.dart'
    as platform;

/// Status koneksi untuk provider dan label kesegaran harga.
enum LiveStatus {
  connecting,
  connected,
  retrying,

  /// Tidak tersambung minimal [LiveSocket.offlineAfter] ("Menyambung ulang…").
  offline,

  /// Tidak tersambung minimal [LiveSocket.staleAfter] ("Data terakhir pukul …"); app tetap
  /// mencoba menyambung.
  stale;

  /// Putus cukup lama untuk diberitahukan ke user.
  bool get isOffline => this == offline || this == stale;
}

typedef WebSocketConnector = WebSocketChannel Function(Uri uri);
typedef LiveSocketFactory = LiveSocket Function(Uri uri);

/// WebSocket harga yang menyambung sendiri (pengganti `LivePricesWS`).
///
/// - Putus/gagal -> coba lagi dengan jeda [backoffSeconds]; jeda kembali ke awal setelah
///   pesan data pertama diterima (bukan sekadar tersambung atau pesan `error`: server yang
///   menerima lalu langsung menutup tetap kena jeda yang makin panjang).
/// - Percobaan yang tidak dijawab dalam [connectTimeout] dianggap gagal. Tanpa ini satu
///   percobaan ke server yang tidak terjangkau menggantung ±2 menit (batas TCP OS) dan
///   menahan semua coba ulang.
/// - App ke background -> koneksi ditutup; kembali -> langsung menyambung tanpa jeda.
/// - Tidak memanggil Invezgo apa pun: server hanya membaca DB dan cache-nya sendiri.
class LiveSocket with WidgetsBindingObserver {
  LiveSocket(this.uri, {WebSocketConnector? connect})
    : _connect = connect ?? platform.connectWebSocket {
    WidgetsBinding.instance.addObserver(this);
    final AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
    _paused = state != null && _isBackground(state);
    _open();
  }

  static const List<int> backoffSeconds = <int>[1, 2, 4, 8, 16, 30];
  static const Duration offlineAfter = Duration(seconds: 5);
  static const Duration staleAfter = Duration(seconds: 30);
  static const Duration connectTimeout = Duration(seconds: 10);

  final Uri uri;
  final WebSocketConnector _connect;
  final StreamController<Map<String, dynamic>> _messages =
      StreamController<Map<String, dynamic>>.broadcast();
  final ValueNotifier<LiveStatus> _status = ValueNotifier<LiveStatus>(
    LiveStatus.connecting,
  );

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retryTimer;
  Timer? _offlineTimer;
  Timer? _connectTimer;
  int _attempt = 0;
  int _generation = 0;
  bool _paused = false;
  bool _closed = false;

  /// Pesan JSON berbentuk map dari server (broadcast).
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  ValueListenable<LiveStatus> get status => _status;

  void _open() {
    if (_closed || _paused) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _startOfflineTimer();
    final int gen = ++_generation;
    final WebSocketChannel channel;
    try {
      channel = _connect(uri);
    } catch (_) {
      _onLost(gen);
      return;
    }
    _channel = channel;
    _connectTimer = Timer(connectTimeout, () => _onLost(gen));
    channel.ready.then(
      (_) {
        if (gen == _generation) _markConnected();
      },
      onError: (Object _) => _onLost(gen),
    );
    _sub = channel.stream.listen(
      (dynamic event) {
        if (gen != _generation) return;
        _markConnected();
        final Map<String, dynamic>? msg = _decode(event);
        if (msg == null) return;
        if (msg['type'] != 'error') _attempt = 0;
        _messages.add(msg);
      },
      onError: (Object _) => _onLost(gen),
      onDone: () => _onLost(gen),
      cancelOnError: false,
    );
  }

  static Map<String, dynamic>? _decode(dynamic event) {
    if (event is! String) return null;
    try {
      final Object? decoded = jsonDecode(event);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  void _markConnected() {
    _connectTimer?.cancel();
    _connectTimer = null;
    _offlineTimer?.cancel();
    _offlineTimer = null;
    _status.value = LiveStatus.connected;
  }

  void _onLost(int gen) {
    if (gen != _generation || _closed || _paused) return;
    _teardown();
    if (!_status.value.isOffline) _status.value = LiveStatus.retrying;
    _startOfflineTimer();
    final int delay =
        backoffSeconds[_attempt.clamp(0, backoffSeconds.length - 1)];
    _attempt++;
    _retryTimer = Timer(Duration(seconds: delay), _open);
  }

  /// Satu hitungan sejak putus ([offlineAfter], lalu [staleAfter]); percobaan menyambung yang
  /// gagal tidak mengulangnya. Dikosongkan saat tersambung atau app ke background.
  void _startOfflineTimer() {
    if (_offlineTimer != null) return;
    _offlineTimer = Timer(offlineAfter, () {
      _status.value = LiveStatus.offline;
      _offlineTimer = Timer(
        staleAfter - offlineAfter,
        () => _status.value = LiveStatus.stale,
      );
    });
  }

  /// Menutup koneksi aktif tanpa menjadwalkan apa pun; callback koneksi lama diabaikan.
  void _teardown() {
    _generation++;
    _connectTimer?.cancel();
    _connectTimer = null;
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close(ws_status.normalClosure);
    _channel = null;
  }

  static bool _isBackground(AppLifecycleState state) =>
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.detached;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed) return;
    if (_isBackground(state)) {
      if (_paused) return;
      _paused = true;
      _retryTimer?.cancel();
      _retryTimer = null;
      _offlineTimer?.cancel();
      _offlineTimer = null;
      _teardown();
    } else if (state == AppLifecycleState.resumed && _paused) {
      _paused = false;
      _attempt = 0;
      _status.value = LiveStatus.connecting;
      _open();
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _offlineTimer?.cancel();
    _teardown();
    _messages.close();
    _status.dispose();
  }
}
