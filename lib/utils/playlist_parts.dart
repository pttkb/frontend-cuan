import 'package:cuan_app/data/model/vbl_models.dart';

/// Part playlist diurutkan menurut `sequence` (urutan dari API tidak dijamin).
List<VblPlaylistVideoItem> sortedParts(List<VblPlaylistVideoItem> videos) =>
    [...videos]..sort((a, b) => a.sequence.compareTo(b.sequence));

/// Part sesudah [currentVideoId] menurut `sequence`; `null` bila sudah part
/// terakhir atau id tidak ada di playlist.
VblPlaylistVideoItem? nextPart(
  List<VblPlaylistVideoItem> videos,
  String currentVideoId,
) {
  final parts = sortedParts(videos);
  final i = parts.indexWhere((v) => v.videoId == currentVideoId);
  if (i < 0 || i + 1 >= parts.length) return null;
  return parts[i + 1];
}

/// Tujuan kartu "Lanjutkan menonton".
class ContinueTarget {
  const ContinueTarget({
    required this.playlistId,
    required this.playlistTitle,
    required this.video,
    required this.isNext,
  });

  final String playlistId, playlistTitle;
  final VblPlaylistVideoItem video;

  /// `true` = part sesudah video terakhir (yang sudah selesai);
  /// `false` = lanjutkan video terakhir yang belum selesai.
  final bool isNext;
}

/// Video terakhir belum selesai → video itu; sudah selesai → part berikutnya.
/// `null` bila video sudah tidak ada di playlist (mis. dinonaktifkan admin)
/// atau tidak ada part sesudahnya.
ContinueTarget? continueTarget(
  VblProgressLatestResponse latest,
  VblPlaylistDetailResponse detail,
) {
  final current = detail.videos
      .where((v) => v.videoId == latest.videoId)
      .firstOrNull;
  if (current == null) return null;
  final video = latest.isCompleted
      ? nextPart(detail.videos, latest.videoId)
      : current;
  if (video == null) return null;
  return ContinueTarget(
    playlistId: detail.playlistId,
    playlistTitle: detail.title.isNotEmpty
        ? detail.title
        : latest.playlistTitle,
    video: video,
    isNext: latest.isCompleted,
  );
}
