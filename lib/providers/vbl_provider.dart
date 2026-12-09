// lib/providers/vbl_provider.dart
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:cuan_app/data/services/vbl_service.dart';
import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/utils/playlist_parts.dart';

class VblProvider extends ChangeNotifier {
  final VblService _svc;
  VblProvider(this._svc);

  // VblService get svc => _svc;
  /* ========= PLAYLIST LIST ========= */
  bool loadingList = false;
  bool loadingMoreList = false;
  String? errList;
  List<VblPlaylistItem>?
  playlists; // nullable biar gampang cek "belum pernah load"
  String? nextCursor;
  VblProgressLatestResponse? videoProgress;
  VblPlaylistProgress? playlistProgressData;

  Future<void> fetchPlaylists({
    String? category,
    String? level,
    String? search,
    int limit = 20,
  }) async {
    loadingList = true;
    errList = null;
    notifyListeners();
    try {
      final r = await _svc.listPlaylists(
        category: category,
        level: level,
        search: search,
        limit: limit,
      );
      playlists = r.items;
      nextCursor = r.nextCursor;
    } catch (e) {
      errList = 'Gagal memuat playlist';
    } finally {
      loadingList = false;
      notifyListeners();
    }
  }

  //load lebih banyak, nambahin ke list yang udah ada (bukan replace)
  Future<void> loadMorePlaylists({int limit = 20}) async {
    if (nextCursor == null || loadingMoreList) return;
    loadingMoreList = true;
    notifyListeners();
    try {
      final r = await _svc.listPlaylists(limit: limit, cursor: nextCursor);
      playlists = [...?playlists, ...r.items];
      nextCursor = r.nextCursor;
    } catch (_) {
      // diamkan; load-more gagal bukan error fatal, data lama tetap tampil
    } finally {
      loadingMoreList = false;
      notifyListeners();
    }
  }

  /* ========= SEARCH (terpisah dari listing utama) ========= */
  bool loadingSearch = false;
  String? errSearch;
  List<VblPlaylistItem>? searchResults;
  String? searchNextCursor;
  bool loadingMoreSearch = false;

  Future<void> searchPlaylists(String query, {int limit = 20}) async {
    loadingSearch = true;
    errSearch = null;
    notifyListeners();
    try {
      final r = await _svc.listPlaylists(search: query, limit: limit);
      searchResults = r.items;
      searchNextCursor = r.nextCursor;
    } catch (e) {
      errSearch = 'Gagal mencari playlist';
    } finally {
      loadingSearch = false;
      notifyListeners();
    }
  }

  Future<void> loadMoreSearchResults(String query, {int limit = 20}) async {
    if (searchNextCursor == null || loadingMoreSearch) return;
    loadingMoreSearch = true;
    notifyListeners();
    try {
      final r = await _svc.listPlaylists(
        search: query,
        limit: limit,
        cursor: searchNextCursor,
      );
      searchResults = [...?searchResults, ...r.items];
      searchNextCursor = r.nextCursor;
    } catch (_) {
    } finally {
      loadingMoreSearch = false;
      notifyListeners();
    }
  }

  void clearSearch() {
    searchResults = null;
    searchNextCursor = null;
    errSearch = null;
    notifyListeners();
  }

  /* ========= PLAYLIST DETAIL (DAFTAR VIDEO) ========= */
  bool loadingDetail = false;
  String? errDetail;
  VblPlaylistDetailResponse? detail;

  Future<void> fetchDetail(String playlistId) async {
    loadingDetail = true;
    errDetail = null;
    notifyListeners();
    try {
      detail = await _svc.playlistDetail(playlistId);
    } catch (e) {
      errDetail = 'Gagal memuat detail playlist';
    } finally {
      loadingDetail = false;
      notifyListeners();
    }
  }

  /* ========= VIDEO DETAIL (URL/DESKRIPSI) ========= */
  bool loadingVideo = false;
  String? errVideo;
  VblVideoDetailResponse? video;
  bool videoLocked = false; // 402 dari backend: video khusus member

  Future<void> fetchVideo(String videoId) async {
    loadingVideo = true;
    errVideo = null;
    videoLocked = false;
    // Kosongkan video sebelumnya: kalau yang ini terkunci, jangan sampai URL video lama yang diputar
    video = null;
    notifyListeners();
    try {
      video = await _svc.videoDetail(videoId);
    } on DioException catch (e) {
      if (e.response?.statusCode == 402) {
        videoLocked = true;
      } else {
        errVideo = 'Gagal memuat video';
      }
    } catch (e) {
      errVideo = 'Gagal memuat video';
    } finally {
      loadingVideo = false;
      notifyListeners();
    }
  }

  /* ========= LATEST PROGRESS ========= */
  VblProgressLatestResponse? latest;

  Future<void> fetchLatestProgress() async {
    try {
      latest = await _svc.latestProgress();
      notifyListeners();
    } catch (_) {
      // diamkan saja; belum ada progres = bukan error fatal
    }
  }

  /* ========= LANJUTKAN MENONTON (kartu di Modul) ========= */
  /// Part yang dilanjutkan dari progres terakhir; `null` = kartu tidak tampil.
  ContinueTarget? continueWatching;

  /// Daftar part milik kartu. Sengaja terpisah dari [detail] (playlist yang
  /// sedang dibuka user).
  VblPlaylistDetailResponse? _continueDetail;
  int _continueSeq = 0; // jawaban yang kalah cepat dibuang

  /// Progres terakhir + daftar part playlist-nya. Belum ada progres (404) atau
  /// gagal → tidak ada kartu.
  Future<void> fetchContinueWatching() async {
    final seq = ++_continueSeq;
    ContinueTarget? next;
    try {
      final l = await _svc.latestProgress();
      final d = await _svc.playlistDetail(l.playlistId);
      if (seq != _continueSeq) return;
      _continueDetail = d;
      next = continueTarget(l, d);
    } catch (_) {
      if (seq != _continueSeq) return;
    }
    continueWatching = next;
    notifyListeners();
  }

  /// Progres baru tersimpan (Lessons menyimpan tiap 10 detik): kartu ikut maju.
  /// Playlist sama → dihitung dari daftar part yang ada, tanpa memuat ulang.
  void _syncContinue(VblProgressLatestResponse l) {
    if (_continueSeq == 0)
      return; // kartu belum pernah dimuat (Modul belum dibuka)
    final d = _continueDetail;
    if (d != null && d.playlistId == l.playlistId) {
      _continueSeq++; // jawaban fetch yang masih jalan sudah lebih lama
      continueWatching = continueTarget(l, d);
    } else {
      unawaited(fetchContinueWatching());
    }
  }

  /* ========= SAVE PROGRESS ========= */
  Future<void> saveProgress({
    required String playlistId,
    required String videoId,
    required double progressPct, // ⬅ nama disamakan dengan pemanggil
    required bool isCompleted, // ⬅ nama disamakan dengan pemanggil
  }) async {
    await _svc.saveProgress(
      playlistId: playlistId,
      videoId: videoId,
      progressPct: progressPct,
      isCompleted: isCompleted,
    );
    // opsional: refresh latest agar UI up-to-date
    try {
      final l = await _svc.latestProgress();
      latest = l;
      _syncContinue(l);
      notifyListeners();
    } catch (_) {}
    // Persen playlist dihitung dari jumlah video completed -> segarkan saat ada yang selesai
    if (isCompleted) await fetchPlaylistProgress(playlistId);
  }

  /* ========= HISTORY ========= */
  bool loadingHistory = false;
  String? errHistory;
  final List<VblHistoryItem> histories = [];
  String? historyCursor;
  bool historyExhausted = false;

  Future<void> fetchHistory({int limit = 50, bool refresh = false}) async {
    if (loadingHistory) return;
    loadingHistory = true;
    errHistory = null;
    if (refresh) {
      histories.clear();
      historyCursor = null;
      historyExhausted = false;
    }
    notifyListeners();

    try {
      final res = await _svc.listHistory(limit: limit, cursor: historyCursor);

      if (refresh) histories.clear();
      histories.addAll(res.items);
      historyCursor = res.nextCursor;
      historyExhausted = res.nextCursor == null || res.items.isEmpty;
    } catch (e) {
      errHistory = 'Gagal memuat riwayat video';
    } finally {
      loadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> loadMoreHistory({int limit = 50}) async {
    if (historyExhausted || loadingHistory) return;
    await fetchHistory(limit: limit);
  }

  Future<VblProgressLatestResponse?> fetchProgressForVideo(
    String videoId,
  ) async {
    try {
      videoProgress = await _svc.progressForVideo(videoId);
      return videoProgress;
    } catch (_) {
      videoProgress = null;
      return null; // belum pernah ditonton, itu normal
    }
  }

  Future<void> fetchPlaylistProgress(String playlistId) async {
    try {
      playlistProgressData = await _svc.playlistProgress(playlistId);
      notifyListeners();
    } catch (_) {
      playlistProgressData = null;
    }
  }
}
