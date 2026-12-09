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

  test('loadMore menambah item dengan cursor sebelumnya, tidak dobel', () async {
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
  });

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
}
