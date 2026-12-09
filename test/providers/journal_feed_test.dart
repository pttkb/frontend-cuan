import 'package:cuan_app/providers/journal_feed.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_journals_service.dart';

void main() {
  late FakeJournalsService svc;
  late JournalFeed feed;

  setUp(() {
    svc = FakeJournalsService();
    feed = JournalFeed(svc);
  });

  test('load meneruskan filter, paid, search, dan limit 20', () async {
    final f = feed.load(
      const JournalQuery(filter: 'research', paid: true, search: 'saham'),
    );
    expect(feed.loading, isTrue);
    final c = svc.calls.single;
    expect(
      [c.filter, c.paid, c.search, c.limit, c.cursor],
      ['research', true, 'saham', 20, null],
    );
    svc.reply(0, [journal('a'), journal('b')], next: 'cur1');
    await f;
    expect(feed.loading, isFalse);
    expect(feed.items.map((e) => e.journalId), ['a', 'b']);
    expect(feed.hasMore, isTrue);
  });

  test(
    'loadMore menambah item dengan cursor sebelumnya, tidak dobel',
    () async {
      final f = feed.load(const JournalQuery());
      svc.reply(0, [journal('a')], next: 'cur1');
      await f;

      final m1 = feed.loadMore();
      final m2 = feed.loadMore(); // ditekan dua kali: satu permintaan
      expect(svc.calls.length, 2);
      expect(svc.calls[1].cursor, 'cur1');
      expect(feed.loadingMore, isTrue);
      svc.reply(1, [journal('b')]);
      await Future.wait([m1, m2]);
      expect(feed.items.map((e) => e.journalId), ['a', 'b']);
      expect(feed.hasMore, isFalse);

      await feed.loadMore(); // sudah habis: tidak meminta lagi
      expect(svc.calls.length, 2);
    },
  );

  test('respons kata kunci lama dibuang saat kata kunci berganti', () async {
    final old = feed.load(const JournalQuery(search: 'ab'));
    final cur = feed.load(const JournalQuery(search: 'abc'));
    svc.reply(1, [journal('abc')]);
    await cur;
    svc.reply(0, [journal('ab')]);
    await old;
    expect(feed.items.map((e) => e.journalId), ['abc']);
    expect(feed.query?.search, 'abc');
  });

  test('clear membuang respons yang masih berjalan', () async {
    final f = feed.load(const JournalQuery(search: 'ab'));
    feed.clear();
    svc.reply(0, [journal('ab')]);
    await f;
    expect(feed.items, isEmpty);
    expect(feed.query, isNull);
    expect(feed.loading, isFalse);
  });

  test('gagal memuat lagi: pesan ramah, item lama tetap', () async {
    final f = feed.load(const JournalQuery());
    svc.reply(0, [journal('a')], next: 'cur1');
    await f;
    final m = feed.loadMore();
    svc.fail(1, Exception('Server sedang gangguan.'));
    await m;
    expect(feed.error, isNotNull);
    expect(feed.items.map((e) => e.journalId), ['a']);
    expect(feed.loadingMore, isFalse);
  });

  test('reload memuat ulang query yang sama dari awal', () async {
    final f = feed.load(const JournalQuery(paid: false));
    svc.reply(0, [journal('a')], next: 'cur1');
    await f;
    final r = feed.reload();
    expect(svc.calls[1].paid, isFalse);
    expect(svc.calls[1].cursor, isNull);
    svc.reply(1, [journal('z')]);
    await r;
    expect(feed.items.map((e) => e.journalId), ['z']);
  });

  test(
    'refresh (kembali dari isi journal): daftar dalam tetap, status kunci diperbarui',
    () async {
      final small = JournalFeed(svc, pageSize: 2);
      final f = small.load(const JournalQuery(paid: true));
      svc.reply(0, [
        journal('a', hasAccess: false),
        journal('b', hasAccess: false),
      ], next: 'c1');
      await f;
      final m = small.loadMore();
      svc.reply(1, [journal('c', hasAccess: false)], next: 'c2');
      await m;

      var notifiedLoading = false;
      small.addListener(() => notifiedLoading |= small.loading);
      final r = small.refresh();
      // tidak kembali ke skeleton, item lama tetap tampil selama memuat
      expect(small.loading, isFalse);
      expect(small.items.length, 3);
      final c = svc.calls.last;
      expect([c.paid, c.limit, c.cursor], [true, 3, null]);

      // habis beli membership: semua terbuka
      svc.reply(2, [journal('a'), journal('b'), journal('c')], next: 'baru');
      await r;
      expect(notifiedLoading, isFalse);
      expect(small.items.map((e) => e.journalId), ['a', 'b', 'c']);
      expect(small.items.every((e) => e.hasAccess), isTrue);
      expect(small.hasMore, isTrue);
      // halaman berikutnya tetap dari posisi sebelum refresh
      small.loadMore();
      expect(svc.calls.last.cursor, 'c2');
    },
  );

  test('refresh gagal: daftar lama tetap tanpa pesan galat', () async {
    final f = feed.load(const JournalQuery());
    svc.reply(0, [journal('a')]);
    await f;
    final r = feed.refresh();
    svc.fail(1, Exception('putus'));
    await r;
    expect(feed.items.map((e) => e.journalId), ['a']);
    expect(feed.error, isNull);
  });

  test('refresh yang kalah cepat dari load baru dibuang', () async {
    final f = feed.load(const JournalQuery(search: 'lama'));
    svc.reply(0, [journal('a')]);
    await f;
    final r = feed.refresh();
    final l = feed.load(const JournalQuery(search: 'baru'));
    svc.reply(2, [journal('z')]);
    await l;
    svc.reply(1, [journal('a', title: 'basi')]);
    await r;
    expect(feed.items.map((e) => e.journalId), ['z']);
  });
}
