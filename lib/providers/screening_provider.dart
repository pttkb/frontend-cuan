import 'dart:async';

import 'package:cuan_app/data/model/screening_models.dart';
import 'package:cuan_app/data/services/screening_service.dart';
import 'package:flutter/foundation.dart';

/// State halaman screening: satu hasil yang sedang dilihat, pemantauan, dan pilihan berita.
class ScreeningProvider extends ChangeNotifier {
  ScreeningProvider(this._service, {this.pollInterval = const Duration(seconds: 4)});

  /// Pemantauan berhenti setelah galat jaringan berturut-turut sebanyak ini.
  static const _maxPollFailures = 5;

  final ScreeningService _service;
  final Duration pollInterval;

  Screening? current;
  bool busy = false;
  bool saving = false;
  String? error;
  final Set<String> selected = {};

  Timer? _timer;
  int _generation = 0; // jawaban untuk permintaan lama diabaikan
  int _pollFailures = 0;
  bool _disposed = false;

  /// Ambil hasil terakhir emiten ini (gratis). Mengembalikan hasilnya bila ada.
  Future<Screening?> loadLatest(String ticker) =>
      _request(() => _service.latest(ticker));

  /// Mulai screening baru (memakai kredit AI).
  Future<Screening?> start(String ticker, String focus) =>
      _request(() => _service.start(ticker, focus: focus.trim()));

  Future<Screening?> _request(Future<Screening?> Function() call) async {
    final generation = ++_generation;
    _timer?.cancel();
    busy = true;
    error = null;
    current = null;
    selected.clear();
    _notify();
    try {
      final result = await call();
      if (generation != _generation) return null;
      current = result;
      _pollFailures = 0;
      _schedulePoll();
      return result;
    } catch (e) {
      if (generation == _generation) error = ScreeningService.messageOf(e);
      return null;
    } finally {
      if (generation == _generation) {
        busy = false;
        _notify();
      }
    }
  }

  void _schedulePoll() {
    final job = current;
    if (_disposed || job == null || !job.isRunning) return;
    final generation = _generation;
    _timer?.cancel();
    _timer = Timer(pollInterval, () async {
      try {
        final result = await _service.fetch(job.id);
        if (generation != _generation) return;
        current = result;
        error = null;
        _pollFailures = 0;
      } catch (e) {
        if (generation != _generation) return;
        if (++_pollFailures >= _maxPollFailures) {
          error =
              '${ScreeningService.messageOf(e)} Screening tetap berjalan di server; '
              'buka lagi dengan "Lihat hasil terakhir".';
          current = null;
        }
      }
      _notify();
      _schedulePoll();
    });
  }

  void toggle(String key) {
    selected.contains(key) ? selected.remove(key) : selected.add(key);
    _notify();
  }

  /// true bila berita pilihan tersimpan.
  Future<bool> saveSelected() async {
    final job = current;
    if (job == null || selected.isEmpty || saving) return false;
    final generation = _generation;
    saving = true;
    error = null;
    _notify();
    try {
      final result = await _service.save(job.id, selected.toList()..sort());
      if (generation != _generation) return false;
      current = result;
      selected.clear();
      return true;
    } catch (e) {
      if (generation == _generation) error = ScreeningService.messageOf(e);
      return false;
    } finally {
      saving = false;
      _notify();
    }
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
