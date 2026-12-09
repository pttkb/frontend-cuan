import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/providers/vbl_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_vbl_service.dart';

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
  late FakeVblService svc;
  late VblProvider vbl;

  setUp(() {
    // urutan acak dan sequence bolong
    svc = FakeVblService(videos: [part('c', 5), part('a', 1), part('b', 2)]);
    vbl = VblProvider(svc);
  });

  test('video terakhir belum selesai → lanjutkan video itu', () async {
    svc.latest = _latest('b');
    await vbl.fetchContinueWatching();
    final t = vbl.continueWatching!;
    expect(
      [t.video.videoId, t.isNext, t.playlistTitle],
      ['b', false, 'Kelas Dasar'],
    );
  });

  test('sudah selesai dan ada part berikutnya → part itu (isNext)', () async {
    svc.latest = _latest('b', done: true);
    await vbl.fetchContinueWatching();
    expect(vbl.continueWatching?.video.videoId, 'c');
    expect(vbl.continueWatching?.isNext, isTrue);
  });

  test('selesai di part terakhir → tidak ada kartu', () async {
    svc.latest = _latest('c', done: true);
    await vbl.fetchContinueWatching();
    expect(vbl.continueWatching, isNull);
  });

  test(
    'belum ada progres (404) → tidak ada kartu, kartu lama hilang',
    () async {
      svc.latest = _latest('a');
      await vbl.fetchContinueWatching();
      expect(vbl.continueWatching, isNotNull);
      svc.latest = null;
      await vbl.fetchContinueWatching();
      expect(vbl.continueWatching, isNull);
    },
  );

  test('tidak mengubah detail playlist yang sedang dibuka', () async {
    await vbl.fetchDetail('lain');
    final before = vbl.detail;
    svc.latest = _latest('a');
    await vbl.fetchContinueWatching();
    expect(identical(vbl.detail, before), isTrue);
    expect(vbl.detail?.playlistId, 'lain');
  });

  test(
    'progres tersimpan di Lessons: kartu ikut maju tanpa muat ulang part',
    () async {
      svc.latest = _latest('a');
      await vbl.fetchContinueWatching();
      final detailCalls = svc.detailCalls;

      await vbl.saveProgress(
        playlistId: 'pl',
        videoId: 'b',
        progressPct: 100,
        isCompleted: true,
      );
      expect(vbl.continueWatching?.video.videoId, 'c');
      expect(vbl.continueWatching?.isNext, isTrue);
      expect(svc.detailCalls, detailCalls);
    },
  );
}
