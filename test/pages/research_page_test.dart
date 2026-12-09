import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/data/model/journal_models.dart';
import 'package:cuan_app/data/services/checkout_service.dart';
import 'package:cuan_app/data/services/journals_service.dart';
import 'package:cuan_app/data/services/qris_service.dart';
import 'package:cuan_app/pages/screen/journal_list_page.dart';
import 'package:cuan_app/pages/screen/research_content_page.dart';
import 'package:cuan_app/pages/screen/research_page.dart';
import 'package:cuan_app/providers/journal_feed.dart';
import 'package:cuan_app/providers/journals_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/fake_journals_service.dart';

class _NoCheckout implements CheckoutService {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

class _NoQris implements QrisService {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

final _main = [
  journal('r1', title: 'Riset premium', paid: true, hasAccess: false),
  journal('k1', title: 'Belajar dasar', type: 'knowledge'),
  journal('f1', title: 'Riset gratis'),
];

Widget _app(FakeJournalsService svc, Widget home) => MultiProvider(
  providers: [
    Provider<JournalsService>.value(value: svc),
    ChangeNotifierProvider(create: (_) => JournalsProvider(svc)),
    ChangeNotifierProvider(
      create: (_) => QrisProvider(_NoCheckout(), _NoQris()),
    ),
  ],
  child: MaterialApp(theme: AppTheme.light, home: home),
);

Future<void> _frames(WidgetTester t, int ms) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

/// Halaman utama dijawab langsung; permintaan lain (cari, Lihat semua) menunggu tes.
FakeJournalsService _svc() =>
    FakeJournalsService()
      ..autoReply = (c) =>
          c.search == null && c.paid == null && c.cursor == null
          ? JournalListResponse(items: _main)
          : null;

void main() {
  testWidgets('tanpa tombol bookmark', (t) async {
    await t.pumpWidget(_app(_svc(), const ResearchPage()));
    await _frames(t, 300);
    expect(find.text('Riset premium'), findsWidgets);
    expect(find.byIcon(Icons.bookmark_border), findsNothing);
    expect(find.byIcon(Icons.bookmark), findsNothing);
  });

  testWidgets(
    'cari di server setelah 400 ms, ikut tab, dan kembali saat dikosongkan',
    (t) async {
      final svc = _svc();
      await t.pumpWidget(_app(svc, const ResearchPage()));
      await _frames(t, 300);
      await t.tap(
        find.text('Research').first,
      ); // chip tab (kartu juga berlabel Research)
      await t.pump();

      await t.enterText(find.byType(TextField), 'saham');
      await t.pump(const Duration(milliseconds: 380));
      expect(svc.calls.where((c) => c.search != null), isEmpty);
      await t.pump(const Duration(milliseconds: 40));
      final call = svc.calls.last;
      expect(
        [call.search, call.filter, call.paid],
        ['saham', 'research', null],
      );

      svc.reply(svc.calls.length - 1, [
        journal('s1', title: 'Saham hasil cari'),
      ]);
      await _frames(t, 300);
      expect(find.text('Saham hasil cari'), findsOneWidget);
      expect(find.text('Free'), findsNothing); // tiga baris diganti hasil cari

      // Kata kunci lain masih dimuat, lalu kolom dikosongkan: hasil lama tidak boleh muncul.
      await t.enterText(find.byType(TextField), 'sahamx');
      await t.pump(const Duration(milliseconds: 420));
      final pending = svc.calls.length - 1;
      await t.enterText(find.byType(TextField), '');
      await t.pump();
      svc.reply(pending, [journal('s2', title: 'Hasil basi')]);
      await _frames(t, 300);
      expect(find.text('Hasil basi'), findsNothing);
      expect(find.text('Free'), findsOneWidget);
    },
  );

  testWidgets('Lihat semua di baris Premium (tab Research) meminta paid=true', (
    t,
  ) async {
    final svc = _svc();
    await t.pumpWidget(_app(svc, const ResearchPage()));
    await _frames(t, 300);
    await t.tap(
      find.text('Research').first,
    ); // chip tab (kartu juga berlabel Research)
    await t.pump();

    final seeAll = find.byKey(const ValueKey('see-all-premium'));
    // baris Premium di bawah layar tes: gulir daftar utama (Scrollable pertama) dulu
    await t.scrollUntilVisible(
      seeAll,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(seeAll);
    await _frames(t, 600);
    expect(find.byType(JournalListPage), findsOneWidget);
    final call = svc.calls.last;
    expect(
      [call.paid, call.filter, call.search, call.limit],
      [true, 'research', null, 20],
    );

    svc.reply(svc.calls.length - 1, [
      journal('p1', title: 'Premium satu', paid: true),
    ], next: 'c1');
    await _frames(t, 300);
    expect(find.text('Premium satu'), findsOneWidget);
    await t.tap(find.text('Muat lebih banyak'));
    await t.pump();
    expect(svc.calls.last.cursor, 'c1');
    expect(svc.calls.last.paid, isTrue);
  });

  testWidgets('isi journal: judul kategori, tanpa ikon cari', (t) async {
    final item = ResearchItem.fromJournal(journal('r1', title: 'Riset gratis'));
    await t.pumpWidget(_app(_svc(), ResearchContentPage(item: item)));
    await _frames(t, 300);
    final bar = find.byType(AppBar);
    expect(
      find.descendant(of: bar, matching: find.text('Research')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bar, matching: find.byIcon(Icons.search)),
      findsNothing,
    );
    expect(find.textContaining(' of '), findsNothing);
  });

  testWidgets('Lihat semua: kembali dari isi journal, daftar tidak dikosongkan', (
    t,
  ) async {
    final svc = FakeJournalsService();
    // hanya halaman pertama dijawab; refresh sesudah kembali dibiarkan menunggu
    svc.autoReply = (c) => svc.calls.length == 1
        ? JournalListResponse(items: [journal('f1', title: 'Riset gratis')])
        : null;
    await t.pumpWidget(
      _app(
        svc,
        const JournalListPage(title: 'Free', query: JournalQuery(paid: false)),
      ),
    );
    await _frames(t, 300);
    await t.tap(find.text('Riset gratis'));
    await _frames(t, 800);
    expect(find.byType(ResearchContentPage), findsOneWidget);

    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await _frames(t, 800);
    expect(find.byType(ResearchContentPage), findsNothing);
    // item lama tetap tampil selama status kuncinya diperbarui
    expect(find.text('Riset gratis'), findsOneWidget);
    final free = svc.calls.where((c) => c.paid == false).toList();
    expect(free.length, 2); // halaman pertama + refresh
    expect(free.last.cursor, isNull);
  });

  testWidgets('selama jeda ketik: memuat, bukan "Tidak ditemukan"', (t) async {
    final svc = _svc();
    await t.pumpWidget(_app(svc, const ResearchPage()));
    await _frames(t, 300);
    await t.enterText(find.byType(TextField), 'saham');
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Tidak ditemukan'), findsNothing);
    expect(find.byType(SkeletonList), findsOneWidget);

    await t.pump(const Duration(milliseconds: 400)); // pencarian terkirim
    svc.reply(svc.calls.length - 1, []);
    await t.pump();
    expect(find.text('Tidak ditemukan'), findsOneWidget);
  });
}
