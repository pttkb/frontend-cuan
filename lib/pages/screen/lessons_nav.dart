import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/lesson.dart';
import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:flutter/widgets.dart';

/// Buka Lessons untuk [video]. Lessons dan daftar part yang sedang terbuka di
/// atas tumpukan dibuang dulu, jadi pindah part tidak menumpuk halaman dan
/// satu kali kembali langsung ke detail playlist (atau Modul).
Future<void> openLessonPart(
  BuildContext context, {
  required Lesson lesson,
  required String playlistId,
  required VblPlaylistVideoItem video,
}) => Navigator.of(context).pushNamedAndRemoveUntil<void>(
  AppRoutes.lessons,
  (r) =>
      r.settings.name != AppRoutes.lessons &&
      r.settings.name != AppRoutes.listVideo,
  arguments: {
    'lesson': lesson,
    'part': video.sequence,
    'playlistId': playlistId,
    'videoId': video.videoId,
    'duration': Duration(seconds: video.duration),
  },
);
