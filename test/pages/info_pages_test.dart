import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/services/info_service.dart';
import 'package:cuan_app/pages/launch/help_page.dart';
import 'package:cuan_app/pages/menu/about_us_page.dart';
import 'package:cuan_app/pages/menu/terms_page.dart';
import 'package:cuan_app/providers/info_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

const _legal = '''**PT Contoh – Aplikasi "Cuan"**

## SYARAT & KETENTUAN
### Pasal 1 Definisi
Isi syarat.

---

## KEBIJAKAN PRIVASI
### Pasal 1 Data yang Kami Kumpulkan
Isi privasi. Hubungi [situs kami](https://contoh.id).''';

class _FakeSvc implements InfoService {
  Map<String, dynamic> terms = {
    'title': 'Syarat',
    'version': 'v1.0',
    'content_md': _legal,
  };
  Map<String, dynamic> faq = {'faqs': <Map<String, dynamic>>[]};
  Map<String, dynamic> about = {
    'company': 'X',
    'version': '1.0.0',
    'description': 'Cuan adalah platform riset pasar modal.',
    'logo_url': '',
    'email': 'cs@contoh.id',
  };
  bool fail = false;

  Future<Map<String, dynamic>> _ret(Map<String, dynamic> v) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (fail) throw Exception('Server sedang gangguan.');
    return v;
  }

  @override
  Future<Map<String, dynamic>> getTerms() => _ret(terms);
  @override
  Future<Map<String, dynamic>> getFaq() => _ret(faq);
  @override
  Future<Map<String, dynamic>> getAbout() => _ret(about);
}

Future<void> _frames(WidgetTester t, int ms) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _open(
  WidgetTester t,
  _FakeSvc svc,
  String route, {
  Object? args,
}) async {
  t.view.physicalSize = const Size(420, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => InfoProvider(svc),
      child: MaterialApp(
        theme: AppTheme.light,
        onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: switch (s.name) {
            AppRoutes.terms => (_) => const TermsPage(),
            AppRoutes.help => (_) => const HelpPage(),
            _ => (_) => const AboutUsPage(),
          },
        ),
        initialRoute: route,
        onGenerateInitialRoutes: (r) => [
          MaterialPageRoute(
            settings: RouteSettings(name: r, arguments: args),
            builder: (_) => switch (r) {
              AppRoutes.terms => const TermsPage(),
              AppRoutes.help => const HelpPage(),
              _ => const AboutUsPage(),
            },
          ),
        ],
      ),
    ),
  );
}

void main() {
  group('splitLegal', () {
    test('dipisah di judul Kebijakan Privasi, pemisah --- dibuang', () {
      final r = splitLegal(_legal);
      expect(r.terms, contains('Pasal 1 Definisi'));
      expect(r.terms, isNot(contains('KEBIJAKAN PRIVASI')));
      expect(r.terms.trimRight().endsWith('---'), isFalse);
      expect(r.privacy, startsWith('## KEBIJAKAN PRIVASI'));
    });

    test('tanpa judul privasi: dokumen utuh', () {
      final r = splitLegal('## Syarat\nIsi.');
      expect(r.privacy, isNull);
      expect(r.terms, '## Syarat\nIsi.');
    });
  });

  group('Syarat & Ketentuan', () {
    testWidgets('frame pertama tidak error (E19), lalu dua tab', (t) async {
      await _open(t, _FakeSvc(), AppRoutes.terms);
      expect(t.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
      await _frames(t, 500);
      expect(find.text('Ketentuan & Privasi'), findsOneWidget);
      expect(find.text('Kebijakan Privasi'), findsOneWidget); // tab
      expect(find.textContaining('Isi syarat'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('link Kebijakan Privasi membuka tab privasi', (t) async {
      await _open(t, _FakeSvc(), AppRoutes.terms, args: LegalSection.privacy);
      await _frames(t, 600);
      expect(find.textContaining('Isi privasi'), findsOneWidget);
      expect(find.textContaining('Isi syarat'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('tautan di dokumen bisa diketuk', (t) async {
      final opened = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          final args = call.arguments as Map?;
          opened.add('${call.method} ${args?['url']}');
          return true;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          null,
        ),
      );
      await _open(t, _FakeSvc(), AppRoutes.terms, args: LegalSection.privacy);
      await _frames(t, 600);
      await t.tapOnText(find.textRange.ofSubstring('situs kami'));
      await _frames(t, 300);
      expect(opened.where((e) => e.contains('https://contoh.id')), isNotEmpty);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('gagal: pesan + Coba lagi, lalu tampil', (t) async {
      final svc = _FakeSvc()..fail = true;
      await _open(t, svc, AppRoutes.terms);
      await _frames(t, 500);
      expect(find.text('Dokumen belum bisa dimuat'), findsOneWidget);
      svc.fail = false;
      await t.tap(find.text('Coba lagi'));
      await _frames(t, 600);
      expect(find.textContaining('Isi syarat'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  group('Bantuan', () {
    testWidgets('FAQ kosong: pesan + Email CS (A25)', (t) async {
      await _open(t, _FakeSvc(), AppRoutes.help);
      expect(t.takeException(), isNull);
      await _frames(t, 500);
      expect(find.text('Belum ada pertanyaan umum'), findsOneWidget);
      expect(find.text('Email CS'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('FAQ per kategori + kartu kontak, jawaban terbuka', (t) async {
      final svc = _FakeSvc()
        ..faq = {
          'faqs': [
            {'category': 'Akun', 'q': 'Cara daftar?', 'a': 'Tekan Daftar.'},
            {'category': null, 'q': 'Apa itu Cuan?', 'a': 'Platform riset.'},
          ],
        };
      await _open(t, svc, AppRoutes.help);
      await _frames(t, 600);
      expect(find.text('Akun'), findsOneWidget);
      expect(find.text('Umum'), findsOneWidget);
      expect(find.text('Masih butuh bantuan?'), findsOneWidget);
      await t.tap(find.text('Cara daftar?'));
      await _frames(t, 400);
      expect(find.text('Tekan Daftar.'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('gagal: Coba lagi', (t) async {
      final svc = _FakeSvc()..fail = true;
      await _open(t, svc, AppRoutes.help);
      await _frames(t, 500);
      expect(find.text('Bantuan belum bisa dimuat'), findsOneWidget);
      svc.fail = false;
      await t.tap(find.text('Coba lagi'));
      await _frames(t, 600);
      expect(find.text('Belum ada pertanyaan umum'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  group('Tentang', () {
    testWidgets('versi, email CS, dan tautan dokumen', (t) async {
      await _open(t, _FakeSvc(), AppRoutes.aboutUs);
      expect(t.takeException(), isNull);
      await _frames(t, 700);
      expect(find.text('Versi 1.0.0'), findsOneWidget);
      expect(find.text('cs@contoh.id'), findsOneWidget);
      expect(find.byTooltip('Salin email'), findsOneWidget);
      expect(find.text('Kebijakan Privasi'), findsOneWidget);

      await t.tap(find.text('Kebijakan Privasi'));
      await _frames(t, 900);
      expect(find.textContaining('Isi privasi'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('gagal: Coba lagi (E17)', (t) async {
      final svc = _FakeSvc()..fail = true;
      await _open(t, svc, AppRoutes.aboutUs);
      await _frames(t, 500);
      expect(find.text('Info aplikasi belum bisa dimuat'), findsOneWidget);
      svc.fail = false;
      await t.tap(find.text('Coba lagi'));
      await _frames(t, 700);
      expect(find.text('cs@contoh.id'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });
}
