import 'package:cuan_app/providers/news_feed.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_news_service.dart';

void main() {
  late FakeNewsService svc;
  late NewsFeed feed;
  final old = DateTime.utc(2026, 12, 30, 3);
  final fresh = DateTime.utc(2026, 12, 30, 3, 30);

  setUp(() {
    svc = FakeNewsService();
    feed = NewsFeed(svc);
  });

  List<String> ids() => [for (final n in feed.items) n.id];

  /// Biarkan balasan yang sudah dikirim diproses.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('halaman pertama: filter diteruskan, 20 berita', () async {
    final f = feed.load(const NewsQuery(kind: 'disclosure', ticker: 'BBCA'));
    expect(feed.loading, isTrue);
    final c = svc.calls.single;
    expect(
      [c.kind, c.ticker, c.limit, c.cursor],
      ['disclosure', 'BBCA', 20, null],
    );
    svc.reply(0, newsPage([news('a'), news('b')], next: 'c1', updatedAt: old));
    await f;
    expect(feed.loading, isFalse);
    expect(ids(), ['a', 'b']);
    expect(feed.hasMore, isTrue);
    expect(feed.updatedAt, old);
    expect(feed.refreshing, isFalse);
  });

  test('halaman berikutnya disambung sekali walau diminta dua kali', () async {
    final f = feed.load(const NewsQuery(ticker: 'BB'));
    svc.reply(0, newsPage([news('a')], next: 'c1'));
    await f;
    final m1 = feed.loadMore();
    final m2 = feed.loadMore();
    expect(svc.calls, hasLength(2));
    expect([svc.calls[1].cursor, svc.calls[1].ticker], ['c1', 'BB']);
    expect(feed.loadingMore, isTrue);
    svc.reply(1, newsPage([news('b')]));
    await Future.wait([m1, m2]);
    expect(ids(), ['a', 'b']);
    expect(feed.hasMore, isFalse);
    await feed.loadMore();
    expect(svc.calls, hasLength(2), reason: 'sudah habis');
  });

  test('halaman berikutnya gagal: daftar tetap, bisa dicoba lagi', () async {
    final f = feed.load(const NewsQuery());
    svc.reply(0, newsPage([news('a')], next: 'c1'));
    await f;
    final m = feed.loadMore();
    svc.fail(1);
    await m;
    expect(ids(), ['a']);
    expect(feed.error, isNotNull);
    expect(feed.loadingMore, isFalse);
    final again = feed.loadMore();
    expect(feed.error, isNull);
    svc.reply(2, newsPage([news('b')]));
    await again;
    expect(ids(), ['a', 'b']);
  });

  test('gagal memuat pertama kali: pesan ramah', () async {
    final f = feed.load(const NewsQuery());
    svc.fail(0, StateError('rahasia'));
    await f;
    expect(feed.items, isEmpty);
    expect(feed.error, isNot(contains('rahasia')));
    expect(feed.loading, isFalse);
  });

  test('balasan filter lama dibuang', () async {
    final a = feed.load(const NewsQuery(ticker: 'BB'));
    final b = feed.load(const NewsQuery(ticker: 'BBCA'));
    svc.reply(1, newsPage([news('bbca')], updatedAt: fresh));
    await b;
    svc.reply(0, newsPage([news('bb')], updatedAt: old, refreshing: true));
    await a;
    expect(ids(), ['bbca']);
    expect(feed.updatedAt, fresh);
    expect(feed.refreshing, isFalse);
  });

  group('memuat ulang tanpa mengosongkan daftar', () {
    setUp(() async {
      final f = feed.load(const NewsQuery());
      svc.reply(0, newsPage([news('a'), news('b')], next: 'c1', updatedAt: old));
      await f;
    });

    test('daftar lama tetap tampil, lalu diganti yang baru', () async {
      final r = feed.refresh();
      expect(ids(), ['a', 'b']);
      expect(feed.loading, isFalse);
      svc.reply(
        1,
        newsPage([news('baru'), news('a')], next: 'c2', updatedAt: fresh),
      );
      expect(await r, isNull);
      expect(ids(), ['baru', 'a']);
      expect(feed.updatedAt, fresh);
      feed.loadMore();
      expect(svc.calls.last.cursor, 'c2');
    });

    test('gagal: daftar lama tetap, pesannya dikembalikan', () async {
      final r = feed.refresh();
      svc.fail(1);
      expect(await r, isNotNull);
      expect(ids(), ['a', 'b']);
      expect(feed.error, isNull, reason: 'bukan galat halaman berikutnya');
    });

    test('halaman berikutnya yang masih berjalan dibuang', () async {
      final m = feed.loadMore();
      final r = feed.refresh();
      svc.reply(2, newsPage([news('baru'), news('a')], next: 'c2'));
      await r;
      expect(feed.loadingMore, isFalse);
      svc.reply(1, newsPage([news('c')]));
      await m;
      expect(ids(), ['baru', 'a'], reason: 'tidak ada berita yang terlompati');
      expect(feed.hasMore, isTrue);
    });

    test('sedang digulir: disimpan dulu, dipasang saat kembali ke atas', () async {
      feed.atTop = false;
      final r = feed.refresh();
      svc.reply(1, newsPage([news('baru'), news('a')], updatedAt: fresh));
      await r;
      expect(ids(), ['a', 'b'], reason: 'baris yang dibaca tidak meloncat');
      expect(feed.updatedAt, old, reason: 'jamnya milik daftar yang tampil');
      feed.atTop = true;
      expect(ids(), ['baru', 'a']);
      expect(feed.updatedAt, fresh);
    });

    test('sedang digulir tapi tidak ada yang baru: cukup jamnya', () async {
      final m = feed.loadMore();
      svc.reply(1, newsPage([news('c')], next: 'c3'));
      await m;
      feed.atTop = false;
      final r = feed.refresh();
      svc.reply(
        2,
        newsPage([news('a'), news('b')], next: 'c1', updatedAt: fresh),
      );
      await r;
      expect(ids(), ['a', 'b', 'c'], reason: 'halaman yang dimuat tetap');
      expect(feed.updatedAt, fresh);
      feed.loadMore();
      expect(svc.calls.last.cursor, 'c3');
    });

    test('ganti filter membuang berita baru yang tertunda', () async {
      feed.atTop = false;
      final r = feed.refresh();
      svc.reply(1, newsPage([news('baru')]));
      await r;
      final f = feed.load(const NewsQuery(ticker: 'BUMI'));
      feed.atTop = true;
      expect(ids(), isEmpty, reason: 'itu milik filter sebelumnya');
      svc.reply(2, newsPage([news('bumi')]));
      await f;
      expect(ids(), ['bumi']);
    });
  });

  group('dibuka lagi (kembali ke app atau ke Home)', () {
    var now = DateTime.utc(2026, 12, 30, 3);

    setUp(() => feed = NewsFeed(svc, now: () => now));

    test('masih baru: tidak dimuat ulang; sudah lama: dimuat ulang', () async {
      final f = feed.load(const NewsQuery());
      svc.reply(0, newsPage([news('a')]));
      await f;
      now = now.add(NewsFeed.staleAfter - const Duration(seconds: 1));
      feed.refreshIfStale();
      expect(svc.calls, hasLength(1));
      now = now.add(const Duration(seconds: 1));
      feed.refreshIfStale();
      expect(svc.calls, hasLength(2));
      svc.reply(1, newsPage([news('b')]));
      await settle();
      expect(ids(), ['b']);
      feed.refreshIfStale();
      expect(svc.calls, hasLength(2), reason: 'baru saja dimuat ulang');
    });

    test('gagal sebelumnya: langsung dicoba lagi', () async {
      final f = feed.load(const NewsQuery());
      svc.fail(0);
      await f;
      feed.refreshIfStale();
      expect(svc.calls, hasLength(2));
      svc.reply(1, newsPage([news('a')]));
      await settle();
      expect(ids(), ['a']);
      expect(feed.error, isNull);
    });

    test('masih dimuat atau sudah ditutup: tidak ada permintaan baru', () async {
      final f = feed.load(const NewsQuery());
      feed.refreshIfStale();
      expect(svc.calls, hasLength(1));
      svc.fail(0);
      await f;
      feed.dispose();
      feed.refreshIfStale();
      expect(svc.calls, hasLength(1));
    });
  });

  group('server sedang mengambil berita baru', () {
    test('dimuat ulang diam-diam sampai selesai', () async {
      feed = NewsFeed(svc, pollEvery: const Duration(milliseconds: 5));
      final f = feed.load(const NewsQuery());
      svc.reply(0, newsPage([news('a')], refreshing: true));
      await f;
      expect(feed.refreshing, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(svc.calls, hasLength(2), reason: 'menunggu balasan, tidak menumpuk');
      svc.reply(1, newsPage([news('b'), news('a')], refreshing: true));
      await settle();
      expect(ids(), ['b', 'a']);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      svc.reply(2, newsPage([news('c'), news('b')], updatedAt: fresh));
      await settle();
      expect(ids(), ['c', 'b']);
      expect(feed.refreshing, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(svc.calls, hasLength(3), reason: 'selesai: berhenti bertanya');
    });

    test('tidak bertanya terus kalau server tidak pernah selesai', () async {
      svc.autoReply = (_) => newsPage([news('a')], refreshing: true);
      feed = NewsFeed(svc, pollEvery: const Duration(milliseconds: 1));
      await feed.load(const NewsQuery());
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(svc.calls.length, 1 + NewsFeed.maxPolls);
      expect(feed.refreshing, isFalse);
    });

    test('jaringan putus di tengah jalan: berhenti, daftar tetap', () async {
      feed = NewsFeed(svc, pollEvery: const Duration(milliseconds: 1));
      final f = feed.load(const NewsQuery());
      svc.reply(0, newsPage([news('a')], refreshing: true));
      await f;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      svc.fail(1);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(ids(), ['a']);
      expect(feed.refreshing, isFalse);
      expect(feed.error, isNull);
      expect(svc.calls, hasLength(2));
    });

    test('ganti filter: tidak lagi bertanya untuk yang lama', () async {
      feed = NewsFeed(svc, pollEvery: const Duration(milliseconds: 5));
      final f = feed.load(const NewsQuery());
      svc.reply(0, newsPage([news('a')], refreshing: true));
      await f;
      final g = feed.load(const NewsQuery(ticker: 'BUMI'));
      svc.reply(1, newsPage([news('bumi')]));
      await g;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(svc.calls, hasLength(2));
      expect(feed.refreshing, isFalse);
    });

    test('halaman ditutup: tidak bertanya lagi', () async {
      feed = NewsFeed(svc, pollEvery: const Duration(milliseconds: 1));
      final f = feed.load(const NewsQuery());
      svc.reply(0, newsPage([news('a')], refreshing: true));
      await f;
      feed.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(svc.calls, hasLength(1));
    });

    test('halaman ditutup selagi memuat: tidak galat', () async {
      final f = feed.load(const NewsQuery());
      feed.dispose();
      svc.reply(0, newsPage([news('a')]));
      await f;
    });
  });
}
