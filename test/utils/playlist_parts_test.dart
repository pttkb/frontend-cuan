import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/utils/playlist_parts.dart';
import 'package:flutter_test/flutter_test.dart';

VblPlaylistVideoItem _v(String id, int seq) => VblPlaylistVideoItem(
  videoId: id,
  title: 'Video $id',
  duration: 60,
  sequence: seq,
);

VblPlaylistDetailResponse _detail(List<VblPlaylistVideoItem> v) =>
    VblPlaylistDetailResponse(
      playlistId: 'pl',
      title: 'Kelas Dasar',
      description: '',
      videos: v,
    );

VblProgressLatestResponse _latest(String videoId, {bool done = false}) =>
    VblProgressLatestResponse(
      playlistId: 'pl',
      playlistTitle: 'Kelas Dasar',
      videoId: videoId,
      videoTitle: 'Video $videoId',
      progressPct: done ? 100 : 40,
      isCompleted: done,
    );

void main() {
  // urutan dari API tidak dijamin, dan sequence bisa bolong (1, 2, 5)
  final shuffled = [_v('c', 5), _v('a', 1), _v('b', 2)];

  group('nextPart', () {
    test('mengikuti urutan sequence, bukan posisi di list', () {
      expect(sortedParts(shuffled).map((e) => e.videoId), ['a', 'b', 'c']);
      expect(nextPart(shuffled, 'a')?.videoId, 'b');
      expect(nextPart(shuffled, 'b')?.videoId, 'c'); // 2 → 5
    });
    test('part terakhir atau id tak dikenal → null', () {
      expect(nextPart(shuffled, 'c'), isNull);
      expect(nextPart(shuffled, 'x'), isNull);
    });
  });

  group('continueTarget', () {
    test('video terakhir belum selesai → lanjutkan video itu', () {
      final t = continueTarget(_latest('b'), _detail(shuffled))!;
      expect(
        [t.video.videoId, t.isNext, t.playlistId, t.playlistTitle],
        ['b', false, 'pl', 'Kelas Dasar'],
      );
    });
    test('sudah selesai dan ada part sesudahnya → part berikutnya', () {
      final t = continueTarget(_latest('b', done: true), _detail(shuffled))!;
      expect([t.video.videoId, t.isNext], ['c', true]);
    });
    test('sudah selesai di part terakhir → null', () {
      expect(
        continueTarget(_latest('c', done: true), _detail(shuffled)),
        isNull,
      );
    });
    test('video sudah tidak ada di playlist (dinonaktifkan) → null', () {
      expect(continueTarget(_latest('hilang'), _detail(shuffled)), isNull);
      expect(
        continueTarget(_latest('hilang', done: true), _detail(shuffled)),
        isNull,
      );
    });
  });

  test(
    'progres playlist: completed_video_ids terbaca, backend lama → kosong',
    () {
      final p = VblPlaylistProgress.fromJson({
        'playlist_id': 'pl',
        'total_videos': 3,
        'completed_videos': 1,
        'overall_pct': 33.3,
        'completed_video_ids': ['a'],
      });
      expect(p.completedVideoIds, {'a'});
      final old = VblPlaylistProgress.fromJson({
        'playlist_id': 'pl',
        'total_videos': 3,
        'completed_videos': 1,
        'overall_pct': 33.3,
      });
      expect(old.completedVideoIds, isEmpty);
    },
  );
}
