import 'dart:async';

import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/data/services/vbl_service.dart';
import 'package:dio/dio.dart';

VblPlaylistVideoItem part(String id, int seq, {String? title}) =>
    VblPlaylistVideoItem(
      videoId: id,
      title: title ?? 'Video $id',
      duration: 60,
      sequence: seq,
    );

/// Service VBL palsu; method yang tidak dipakai tes melempar.
class FakeVblService implements VblService {
  FakeVblService({
    List<VblPlaylistVideoItem>? videos,
    this.completed = const [],
    this.playlistTitle = 'Kelas Dasar',
  }) : videos = videos ?? [part('v1', 1), part('v2', 2)];

  List<VblPlaylistVideoItem> videos;
  List<String> completed;
  String playlistTitle;

  /// Jawaban /vbl/progress/latest; `null` = 404 (belum ada progres).
  VblProgressLatestResponse? latest;

  int progressCalls = 0, detailCalls = 0;

  /// Kalau diisi, detail playlist baru dijawab setelah gerbang ini selesai.
  Completer<void>? detailGate;

  @override
  Future<VblPlaylistDetailResponse> playlistDetail(String playlistId) async {
    detailCalls++;
    await detailGate?.future;
    return VblPlaylistDetailResponse(
      playlistId: playlistId,
      title: playlistTitle,
      description: 'Deskripsi',
      videos: videos,
    );
  }

  @override
  Future<VblPlaylistProgress> playlistProgress(String playlistId) async {
    progressCalls++;
    final total = videos.length;
    return VblPlaylistProgress(
      playlistId: playlistId,
      totalVideos: total,
      completedVideos: completed.length,
      overallPct: total == 0 ? 0 : completed.length / total * 100,
      completedVideoIds: completed.toSet(),
    );
  }

  @override
  Future<VblProgressLatestResponse> latestProgress() async {
    final l = latest;
    if (l == null) {
      throw DioException(
        requestOptions: RequestOptions(path: '/vbl/progress/latest'),
        response: Response(
          requestOptions: RequestOptions(path: '/vbl/progress/latest'),
          statusCode: 404,
        ),
      );
    }
    return l;
  }

  /// Video terkunci (402): Lessons tidak membuat pemutar YouTube di tes.
  @override
  Future<VblVideoDetailResponse> videoDetail(String videoId) async =>
      throw DioException(
        requestOptions: RequestOptions(path: '/vbl/videos/$videoId'),
        response: Response(
          requestOptions: RequestOptions(path: '/vbl/videos/$videoId'),
          statusCode: 402,
        ),
      );

  /// Simpan progres: perbarui jawaban latest seperti backend.
  @override
  Future<bool> saveProgress({
    required String playlistId,
    required String videoId,
    required double progressPct,
    required bool isCompleted,
  }) async {
    latest = VblProgressLatestResponse(
      playlistId: playlistId,
      playlistTitle: playlistTitle,
      videoId: videoId,
      videoTitle: 'Video $videoId',
      progressPct: progressPct,
      isCompleted: isCompleted,
    );
    if (isCompleted && !completed.contains(videoId)) {
      completed = [...completed, videoId];
    }
    return true;
  }

  @override
  Future<VblProgressLatestResponse> progressForVideo(String videoId) =>
      latestProgress();

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}
