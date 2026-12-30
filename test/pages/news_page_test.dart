import 'dart:async';

import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/components/lazy_tab_stack.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/data/model/candle_item.dart';
import 'package:cuan_app/data/model/dividend_item.dart';
import 'package:cuan_app/data/model/key_stats_latest.dart';
import 'package:cuan_app/data/model/news_models.dart';
import 'package:cuan_app/data/model/ratio_item.dart';
import 'package:cuan_app/data/model/stock_detail.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/live_socket.dart';
import 'package:cuan_app/data/services/news_service.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/news_page.dart';
import 'package:cuan_app/pages/screen/stock_detail_page.dart';
import 'package:cuan_app/providers/stock_detail_provider.dart';
import 'package:cuan_app/providers/stocks_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/fake_news_service.dart';
import '../support/fake_web_socket.dart';

/// Backend saham yang tidak pernah menjawab: yang diuji hanya halamannya terbuka.
class _SilentStocks implements StocksService {
  @override
  Future<StockDetail> getDetail(String ticker) => Completer<StockDetail>().future;

  @override
  Future<CandlePayload> getCandlePayload(
    String ticker, {
    String interval = '1d',
    int limit = 300,
  }) => Completer<CandlePayload>().future;

  @override
  Future<KeyStatsLatest> getKeyStatsLatest(
    String ticker, {
    String basis = 'TTM',
  }) => Completer<KeyStatsLatest>().future;

  @override
  Future<List<DividendItem>> getDividends(
    String ticker, {
    int years = 6,
  }) => Completer<List<DividendItem>>().future;

  @override
  Future<List<RatioItem>> getRatios(
    String ticker, {
    String period = 'Q',
    int limit = 24,
  }) => Completer<List<RatioItem>>().future;

  @override
  Future<List<dynamic>> getEarningsMatrix(String ticker) =>
      Completer<List<dynamic>>().future;

  @override
  Future<List<StockListItem>> list({String? filter, int limit = 10}) async =>
      [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoAuth implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Bukan pumpAndSettle: kilau skeleton dan spinner berputar terus.
Future<void> _frames(WidgetTester t, [int ms = 500]) async {
  for (var e = 0; e < ms; e += 50) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _open(
  WidgetTester t,
  FakeNewsService svc, {
  Size size = const Size(400, 800),
  double textScale = 1,
  ThemeData? theme,
  Widget page = const NewsPage(),
}) async {
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    Provider<NewsService>.value(
      value: svc,
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: page!,
        ),
        home: page,
      ),
    ),
  );
  await _frames(t);
}

/// Halaman berisi 20 berita bernomor.
List<NewsItem> _twenty(int from) => [
  for (var i = from; i < from + 20; i++) news('$i', title: 'Kabar nomor $i.'),
];

final _list = find.byType(ListView);
double _offset(WidgetTester t) =>
    t.widget<ListView>(_list).controller!.position.pixels;

void main() {
  testWidgets('memuat, lalu judul, sumber, dan kode saham tampil', (t) async {
    final svc = FakeNewsService();
    await _open(t, svc);
    expect(find.byType(SkeletonList), findsOneWidget);
    svc.reply(
      0,
      newsPage([
        news(
          'a',
          title: 'Rencana RUPS Luar Biasa',
          disclosure: true,
          tickers: ['BUMI'],
          at: DateTime.utc(2026, 12, 1, 3, 30),
        ),
        news('b', tickers: ['BBCA', 'BBRI', 'BMRI', 'BBNI', 'BRIS']),
      ], updatedAt: DateTime.utc(2026, 12, 1, 4)),
    );
    await _frames(t);
    expect(find.byType(SkeletonList), findsNothing);
    expect(find.text('Rencana RUPS Luar Biasa'), findsOneWidget);
    expect(find.text('Keterbukaan IDX · 1 Des 2026, 10:30 WIB'), findsOneWidget);
    expect(find.textContaining('IDX Channel · '), findsOneWidget);
    expect(find.text('BUMI'), findsOneWidget);
    expect(find.text('BMRI'), findsOneWidget);
    expect(find.text('BBNI'), findsNothing, reason: 'cukup tiga kode');
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('Diperbarui 1 Des 2026, 11:00 WIB'), findsOneWidget);
  });

  group('20 berita per muat', () {
    testWidgets('berikutnya dimuat sendiri saat mendekati bawah', (t) async {
      final svc = FakeNewsService();
      await _open(t, svc);
      svc.reply(0, newsPage(_twenty(0), next: 'c1'));
      await _frames(t);
      expect(svc.calls, hasLength(1), reason: 'belum digulir');
      await t.drag(_list, const Offset(0, -900));
      await _frames(t);
      expect(svc.calls, hasLength(2));
      expect(svc.calls[1].cursor, 'c1');
      svc.reply(1, newsPage(_twenty(20)));
      await _frames(t);
      await t.fling(_list, const Offset(0, -3000), 8000);
      await _frames(t, 3000);
      expect(find.text('Kabar nomor 39.'), findsOneWidget);
      expect(find.byType(CuanSpinner), findsNothing);
      expect(svc.calls, hasLength(2), reason: 'sudah habis');
    });

    testWidgets('daftar yang tidak memenuhi layar tetap disambung', (t) async {
      final svc = FakeNewsService();
      await _open(t, svc);
      svc.reply(0, newsPage([news('a')], next: 'c1'));
      await _frames(t);
      expect(svc.calls, hasLength(2));
      expect(find.byType(CuanSpinner), findsOneWidget);
    });

    testWidgets('gagal: pesan dan Coba lagi, tidak mencoba terus', (t) async {
      final svc = FakeNewsService();
      await _open(t, svc);
      svc.reply(0, newsPage(_twenty(0), next: 'c1'));
      await _frames(t);
      await t.fling(_list, const Offset(0, -3000), 8000);
      await _frames(t, 3000);
      svc.fail(1);
      await _frames(t);
      expect(find.text('Berita belum bisa dimuat.'), findsOneWidget);
      await t.drag(_list, const Offset(0, -100));
      await _frames(t);
      expect(svc.calls, hasLength(2));
      expect(find.text('Kabar nomor 19.'), findsOneWidget);
      await t.tap(find.text('Coba lagi'));
      await _frames(t);
      svc.reply(2, newsPage([news('b')]));
      await _frames(t);
      expect(find.text('Berita b'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
    });
  });

  testWidgets('filter: hanya jenis yang dipilih, mulai dari atas', (t) async {
    final svc = FakeNewsService();
    await _open(t, svc);
    svc.reply(0, newsPage(_twenty(0)));
    await _frames(t);
    await t.drag(_list, const Offset(0, -700));
    await _frames(t);
    expect(_offset(t), greaterThan(0));
    await t.tap(find.text('Keterbukaan IDX'));
    await _frames(t);
    expect(svc.calls.last.kind, 'disclosure');
    expect(find.byType(SkeletonList), findsOneWidget);
    svc.reply(1, newsPage(_twenty(50)));
    await _frames(t);
    expect(_offset(t), 0);
    expect(find.text('Kabar nomor 50.'), findsOneWidget);
    await t.drag(_list, const Offset(0, -700));
    await _frames(t);
    svc.autoReply = (_) => newsPage(_twenty(80));
    await t.tap(find.text('Berita'));
    await _frames(t);
    expect(svc.calls.last.kind, 'news');
    expect(_offset(t), 0, reason: 'jawaban datang sebelum kerangka sempat tampil');
    await t.tap(find.text('Berita'));
    await _frames(t);
    expect(svc.calls, hasLength(3), reason: 'sudah terpilih');
  });

  group('cari kode saham', () {
    Future<FakeNewsService> start(WidgetTester t) async {
      final svc = FakeNewsService((_) => newsPage([news('a')]));
      await _open(t, svc);
      return svc;
    }

    testWidgets('mulai dua huruf, sekali setelah selesai mengetik', (t) async {
      final svc = await start(t);
      await t.enterText(find.byType(TextField), 'b');
      await _frames(t, 1000);
      expect(svc.calls, hasLength(1), reason: 'satu huruf terlalu luas');
      await t.enterText(find.byType(TextField), 'bb');
      await t.pump(const Duration(milliseconds: 200));
      await t.enterText(find.byType(TextField), 'bb ca!');
      await _frames(t, 1000);
      expect([for (final c in svc.calls) c.ticker], ['', 'BBCA']);
      expect(find.text('BBCA'), findsOneWidget, reason: 'tampil huruf besar');
    });

    testWidgets('tombol cari di keyboard: langsung, tanpa menunggu', (t) async {
      final svc = await start(t);
      await t.enterText(find.byType(TextField), 'BUMI');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pump();
      expect(svc.calls.last.ticker, 'BUMI');
      await _frames(t, 1000);
      expect(svc.calls, hasLength(2), reason: 'tidak dua kali');
    });

    testWidgets('dihapus: kembali ke semua berita, filternya tetap', (t) async {
      final svc = await start(t);
      await t.tap(find.text('Berita'));
      await t.enterText(find.byType(TextField), 'BUMI');
      await _frames(t, 1000);
      expect([svc.calls.last.kind, svc.calls.last.ticker], ['news', 'BUMI']);
      await t.tap(find.byTooltip('Hapus pencarian'));
      await _frames(t, 1000);
      expect([svc.calls.last.kind, svc.calls.last.ticker], ['news', '']);
      expect(find.text('BUMI'), findsNothing);
      expect(find.byTooltip('Hapus pencarian'), findsNothing);
    });

    testWidgets('tidak ada hasil: disebut kodenya', (t) async {
      final svc = await start(t);
      svc.autoReply = (_) => newsPage([], refreshing: true);
      await t.enterText(find.byType(TextField), 'ZZZZ');
      await _frames(t, 1000);
      expect(find.text('Belum ada berita ZZZZ'), findsOneWidget);
      expect(find.textContaining('filter Semua'), findsNothing);
      await t.tap(find.text('Berita'));
      await _frames(t);
      expect(find.textContaining('filter Semua'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  group('server sedang mengambil berita baru', () {
    testWidgets('pertama kali: tetap memuat, bukan "belum ada"', (t) async {
      final svc = FakeNewsService();
      await _open(t, svc);
      svc.reply(0, newsPage([], refreshing: true));
      await _frames(t);
      expect(find.byType(SkeletonList), findsOneWidget);
      expect(find.text('Memperbarui…'), findsOneWidget);
      await _frames(t, 4000);
      svc.reply(1, newsPage([news('a')], updatedAt: DateTime.utc(2026, 12, 1)));
      await _frames(t);
      expect(find.text('Berita a'), findsOneWidget);
      expect(find.text('Memperbarui…'), findsNothing);
    });

    testWidgets('sedang membaca di bawah: isinya tidak meloncat', (t) async {
      final svc = FakeNewsService();
      await _open(t, svc);
      svc.reply(0, newsPage(_twenty(0), refreshing: true));
      await _frames(t);
      await t.drag(_list, const Offset(0, -700));
      await _frames(t);
      final row = find.text('Kabar nomor 10.');
      final before = t.getTopLeft(row).dy;
      await _frames(t, 4000);
      svc.reply(1, newsPage([news('baru'), ..._twenty(0).take(19)]));
      await _frames(t);
      expect(t.getTopLeft(row).dy, before);
      await t.fling(_list, const Offset(0, 3000), 8000);
      await _frames(t, 3000);
      expect(find.text('Berita baru'), findsOneWidget);
    });
  });

  group('gagal dan kosong', () {
    testWidgets('gagal memuat: Coba lagi', (t) async {
      final svc = FakeNewsService();
      await _open(t, svc);
      svc.fail(0);
      await _frames(t);
      expect(find.text('Gagal memuat'), findsOneWidget);
      await t.tap(find.text('Coba lagi'));
      await _frames(t);
      svc.reply(1, newsPage([news('a')]));
      await _frames(t);
      expect(find.text('Berita a'), findsOneWidget);
    });

    testWidgets('tab News dibuka lagi: dimuat ulang; selama tertutup: diam', (t) async {
      final svc = FakeNewsService();
      final tab = ValueNotifier(0);
      addTearDown(tab.dispose);
      await _open(
        t,
        svc,
        page: ValueListenableBuilder(
          valueListenable: tab,
          builder: (_, index, _) => LazyTabStack(
            index: index,
            children: const [NewsPage(), Placeholder()],
          ),
        ),
      );
      svc.fail(0);
      await _frames(t);

      tab.value = 1;
      await _frames(t);
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(svc.calls, hasLength(1));

      tab.value = 0;
      await _frames(t);
      expect(svc.calls, hasLength(2));
      svc.reply(1, newsPage([news('a')]));
      await _frames(t);
      expect(find.text('Berita a'), findsOneWidget);
    });

    testWidgets('kembali ke app setelah gagal: dicoba lagi sendiri', (t) async {
      final svc = FakeNewsService();
      await _open(t, svc);
      svc.fail(0);
      await _frames(t);
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(svc.calls, hasLength(2));
      svc.reply(1, newsPage([news('a')]));
      await _frames(t);
      expect(find.text('Berita a'), findsOneWidget);
    });

    testWidgets('belum ada berita sama sekali', (t) async {
      await _open(t, FakeNewsService((_) => newsPage([])));
      expect(find.text('Belum ada berita'), findsOneWidget);
    });

    testWidgets('tarik ke bawah: dimuat ulang; gagal: diberi tahu', (t) async {
      final svc = FakeNewsService();
      await _open(t, svc);
      svc.reply(0, newsPage(_twenty(0)));
      await _frames(t);
      Future<void> pull() async {
        final finger = await t.startGesture(t.getCenter(_list));
        for (var i = 0; i < 6; i++) {
          await finger.moveBy(const Offset(0, 40));
          await t.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await _frames(t);
      }

      await pull();
      expect(svc.calls, hasLength(2));
      svc.reply(1, newsPage([news('baru'), ..._twenty(0)]));
      await _frames(t, 1000);
      expect(find.text('Berita baru'), findsOneWidget);

      await pull();
      svc.fail(2);
      await _frames(t, 1000);
      expect(find.textContaining('Gagal memperbarui.'), findsOneWidget);
      expect(find.text('Berita baru'), findsOneWidget);
    });
  });

  group('diketuk', () {
    testWidgets('ada link: dibuka di luar app', (t) async {
      final opened = <Object?>[];
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        opened.add((call.arguments as Map)['url']);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const pdf = 'https://www.idx.id/StaticData/a.pdf';
      await _open(
        t,
        FakeNewsService(
          (_) => newsPage([news('a', disclosure: true, url: pdf)]),
        ),
      );
      await t.tap(find.text('Berita a'));
      await _frames(t);
      expect(opened, [pdf]);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('tanpa link: judul lengkap dan tombol ke sahamnya', (t) async {
      final title = 'Laba bank besar tumbuh ' * 12;
      final api = _SilentStocks();
      final connect = FakeConnector();
      LiveSocket socket(Uri uri) => LiveSocket(uri, connect: connect.call);
      final detail = StockDetailProvider(api, openSocket: socket);
      final stocks = StocksProvider(api, _NoAuth(), openSocket: socket);
      t.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MultiProvider(
          providers: [
            Provider<NewsService>.value(
              value: FakeNewsService(
                (_) => newsPage([
                  news(
                    'a',
                    title: title,
                    source: 'Invezgo',
                    tickers: ['BBCA', 'BBRI', 'BMRI', 'BBNI'],
                  ),
                ]),
              ),
            ),
            Provider<StocksService>.value(value: api),
            ChangeNotifierProvider.value(value: detail),
            ChangeNotifierProvider.value(value: stocks),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const NewsPage()),
        ),
      );
      await _frames(t);
      await t.tap(find.text(title));
      await _frames(t);
      final sheet = find.byType(BottomSheet);
      final full = find.descendant(of: sheet, matching: find.text(title));
      expect(t.widget<Text>(full).maxLines, isNull);
      await t.tap(find.descendant(of: sheet, matching: find.text('BBNI')));
      await _frames(t, 1000);
      expect(sheet, findsNothing);
      expect(t.widget<StockDetailPage>(find.byType(StockDetailPage)).ticker, 'BBNI');

      await t.pumpWidget(const SizedBox());
      detail.dispose();
      stocks.dispose();
      await t.pump(const Duration(seconds: 30));
    });
  });

  testWidgets('tab News di HP kecil dengan keyboard terbuka: hasilnya tetap terlihat', (t) async {
    final svc = FakeNewsService(
      (c) => newsPage(c.ticker == 'ZZZZ' ? [] : [news('a')]),
    );
    await _open(
      t,
      svc,
      size: const Size(320, 640),
      textScale: 1.3,
      page: const Scaffold(
        body: LazyTabStack(index: 0, children: [NewsPage()]),
        bottomNavigationBar: SizedBox(height: 72),
      ),
    );
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.enterText(find.byType(TextField), 'bbca');
    await _frames(t, 800);
    expect(t.takeException(), isNull);
    expect(t.getBottomLeft(find.text('Berita a')).dy, lessThan(640 - 280));

    await t.enterText(find.byType(TextField), 'zzzz');
    await _frames(t, 800);
    expect(t.takeException(), isNull);
    expect(
      t.getTopLeft(find.text('Belum ada berita ZZZZ')).dy,
      lessThan(640 - 280),
    );
  });

  for (final (name, theme) in [
    ('terang', AppTheme.light),
    ('gelap', AppTheme.dark),
  ]) {
    testWidgets('mode $name, HP kecil, huruf besar: tidak ada yang meluber', (
      t,
    ) async {
      final long = news(
        'a',
        title: 'Penyampaian Bukti Iklan Informasi Laporan Keuangan ' * 4,
        disclosure: true,
        tickers: ['BUMI', 'BRMS', 'DEWA', 'ENRG'],
        url: 'https://www.idx.id/a.pdf',
      );
      final svc = FakeNewsService(
        (_) => newsPage([long], updatedAt: DateTime.utc(2026, 11, 28)),
      );
      await _open(
        t,
        svc,
        size: const Size(320, 568),
        textScale: 2,
        theme: theme,
      );
      expect(t.takeException(), isNull);
      expect(find.text(long.title), findsOneWidget);
    });
  }
}
