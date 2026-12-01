import 'dart:async';

import 'package:cuan_app/data/model/chat_models.dart';
import 'package:cuan_app/data/services/chat_service.dart';
import 'package:cuan_app/data/services/screening_service.dart';
import 'package:flutter/foundation.dart';

/// State halaman Chat AI: percakapan yang dibuka, pengiriman, dan pemantauan jawaban.
class ChatProvider extends ChangeNotifier {
  ChatProvider(this._service, {this.pollInterval = const Duration(seconds: 3)});

  /// Pemantauan berhenti setelah galat jaringan berturut-turut sebanyak ini.
  static const _maxPollFailures = 5;

  final ChatService _service;
  final Duration pollInterval;

  ChatThread? thread;
  bool sending = false;
  bool loading = false;
  String? error;
  final Set<String> savingProposals = {};

  Timer? _timer;
  int _generation = 0; // ganti percakapan membatalkan jawaban permintaan lama
  int _pollFailures = 0;
  bool _disposed = false;

  /// true selama menunggu server: kirim pertanyaan baru dinonaktifkan.
  bool get waiting => sending || loading || (thread?.isRunning ?? false);

  /// true bila pertanyaan diterima server.
  Future<bool> send(String text) async {
    final message = text.trim();
    if (waiting || message.isEmpty) return false;
    final generation = _generation;
    final current = thread;
    sending = true;
    error = null;
    _notify();
    try {
      final result = current == null
          ? await _service.start(message)
          : await _service.send(current.id, message);
      if (generation != _generation) return false;
      thread = result;
      _pollFailures = 0;
      _schedulePoll();
      return true;
    } catch (e) {
      if (generation == _generation) error = ScreeningService.messageOf(e);
      return false;
    } finally {
      if (generation == _generation) {
        sending = false;
        _notify();
      }
    }
  }

  void newChat() {
    _reset();
    _notify();
  }

  Future<List<ChatSummary>> history() => _service.history();

  /// Buka percakapan lama, atau muat ulang yang sedang dibuka.
  Future<void> open(String chatId) async {
    final keep = thread?.id == chatId ? thread : null;
    _reset();
    thread = keep;
    final generation = _generation;
    loading = true;
    _notify();
    try {
      final result = await _service.fetch(chatId);
      if (generation != _generation) return;
      thread = result;
      _schedulePoll();
    } catch (e) {
      if (generation == _generation) error = ScreeningService.messageOf(e);
    } finally {
      if (generation == _generation) {
        loading = false;
        _notify();
      }
    }
  }

  Future<bool> saveProposal(String turnId, int index) async {
    final key = '$turnId:$index';
    if (!savingProposals.add(key)) return false;
    final generation = _generation;
    error = null;
    _notify();
    try {
      final result = await _service.saveProposal(turnId, index);
      if (generation != _generation) return false;
      thread = result;
      return true;
    } catch (e) {
      if (generation == _generation) error = ScreeningService.messageOf(e);
      return false;
    } finally {
      savingProposals.remove(key);
      _notify();
    }
  }

  void _schedulePoll() {
    final current = thread;
    if (_disposed || current == null || !current.isRunning) return;
    final generation = _generation;
    _timer?.cancel();
    _timer = Timer(pollInterval, () async {
      try {
        final result = await _service.fetch(current.id);
        if (generation != _generation) return;
        thread = result;
        error = null;
        _pollFailures = 0;
      } catch (e) {
        if (generation != _generation) return;
        if (++_pollFailures >= _maxPollFailures) {
          error =
              '${ScreeningService.messageOf(e)} Jawaban tetap dikerjakan di server.';
          _notify();
          return; // lanjut lewat tombol "Muat ulang"
        }
      }
      _notify();
      _schedulePoll();
    });
  }

  void _reset() {
    _generation++;
    _timer?.cancel();
    thread = null;
    sending = false;
    loading = false;
    error = null;
    _pollFailures = 0;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
