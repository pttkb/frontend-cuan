import 'dart:convert';
import 'dart:typed_data';

import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/model/screening_models.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/screening_service.dart';
import 'package:cuan_app/pages/menu/settings_page.dart';
import 'package:cuan_app/pages/screen/news_screening_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/screening_provider.dart';
import 'package:cuan_app/styles/theme_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeStorage extends TokenStorage {
  @override
  Future<String?> getAccess() async => 'a1';

  @override
  Future<String?> getRefresh() async => 'r1';
}

class _MeServer implements HttpClientAdapter {
  _MeServer(this.role);
  final String role;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode({'name': 'Tes', 'email': 'a@b.c', 'role': role, 'is_member': false}),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

Screening _job(String status, {List<String> saved = const []}) =>
    Screening.fromJson({
      'screening_id': 'job-1',
      'ticker': 'WIFI',
      'status': status,
      'created_at': '2026-12-01T07:00:00Z',
      'cost_usd': status == 'done' ? 0.376 : null,
      'summary': status == 'done' ? 'Satu berita layak jadi pendukung.' : null,
      'items': status != 'done'
          ? []
          : [
              {
                'key': 'B1',
                'source_name': 'IDX Channel',
                'title': 'Harga menguat hari ini',
                'published_at': '2026-12-01T01:00:00Z',
                'verdict': 'bias',
                'reason': 'Hanya pergerakan harga.',
                'saved': saved.contains('B1'),
                'reused': true,
              },
              {
                'key': 'B2',
                'source_name': 'Keterbukaan Informasi IDX',
                'title': 'Kontrak baru',
                'published_at': '2026-11-30T01:00:00Z',
                'url': 'https://www.idx.id/x.pdf',
                'verdict': 'berpengaruh',
                'impact': 'positif',
                'confidence': 'tinggi',
                'reason': 'Menambah pendapatan.',
                'key_facts': ['Nilai kontrak Rp1 triliun'],
                'saved': saved.contains('B2'),
              },
            ],
    });

class _FakeService implements ScreeningService {
  final calls = <String>[];

  @override
  Future<Screening> start(String ticker, {String focus = ''}) async {
    calls.add('start $ticker "$focus"');
    return _job('running');
  }

  @override
  Future<Screening> fetch(String id) async {
    calls.add('fetch $id');
    return _job('done');
  }

  @override
  Future<Screening?> latest(String ticker) async {
    calls.add('latest $ticker');
    return null;
  }

  @override
  Future<Screening> save(String id, List<String> keys) async {
    calls.add('save $id ${keys.join(',')}');
    return _job('done', saved: keys);
  }
}

Future<AuthProvider> _signedIn(WidgetTester tester, String role) async {
  final storage = _FakeStorage();
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))
    ..httpClientAdapter = _MeServer(role);
  final auth = AuthProvider(
    storage,
    authService: AuthService.withDio(dio, storage),
  );
  await tester.runAsync(auth.bootstrap);
  return auth;
}

Future<_FakeService> _openPage(
  WidgetTester tester,
  String role, {
  Size size = const Size(500, 2000),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final auth = await _signedIn(tester, role);
  final service = _FakeService();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(
          create: (_) => ScreeningProvider(
            service,
            pollInterval: const Duration(milliseconds: 100),
          ),
        ),
      ],
      child: const MaterialApp(home: NewsScreeningPage()),
    ),
  );
  return service;
}

void main() {
  testWidgets('superadmin: screening sampai selesai lalu simpan pilihan', (
    tester,
  ) async {
    final service = await _openPage(tester, 'superadmin');

    await tester.enterText(find.byType(TextField).first, 'wifi');
    await tester.enterText(find.byType(TextField).last, ' dampak ke laba ');
    await tester.tap(find.widgetWithText(FilledButton, 'Screening'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Jalankan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(service.calls, ['start WIFI "dampak ke laba"']);
    expect(find.textContaining('AI sedang membaca berita WIFI'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.text('BERPENGARUH'), findsOneWidget);
    expect(find.text('BIAS'), findsOneWidget);
    // hanya B1 yang penilaiannya diambil dari screening sebelumnya
    expect(find.text('Penilaian sebelumnya'), findsOneWidget);
    expect(find.text('Satu berita layak jadi pendukung.'), findsOneWidget);
    expect(find.textContaining(r'biaya ±US$0.38'), findsOneWidget);
    // belum ada pilihan: tombol simpan mati, tidak ada yang dipilih otomatis
    expect(find.text('Pilih berita pendukung'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pilih-B2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan 1 berita pendukung'));
    await tester.pumpAndSettle();
    expect(service.calls.last, 'save job-1 B2');
    expect(find.text('Tersimpan'), findsOneWidget);
  });

  testWidgets('kode salah atau Batal tidak memakai kredit', (tester) async {
    final service = await _openPage(tester, 'superadmin');

    await tester.enterText(find.byType(TextField).first, 'AB');
    await tester.tap(find.widgetWithText(FilledButton, 'Screening'));
    await tester.pumpAndSettle();
    expect(find.text('Isi kode saham, misalnya WIFI.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'WIFI');
    await tester.tap(find.widgetWithText(FilledButton, 'Screening'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);

    await tester.tap(find.text('Lihat hasil terakhir'));
    await tester.pumpAndSettle();
    expect(service.calls, ['latest WIFI']);
  });

  testWidgets('layar HP sempit: hasil tampil tanpa overflow', (tester) async {
    await _openPage(tester, 'superadmin', size: const Size(360, 740));
    await tester.enterText(find.byType(TextField).first, 'WIFI');
    await tester.tap(find.widgetWithText(FilledButton, 'Screening'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Jalankan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();

    // gulir sampai bawah: semua kartu & tombol ikut dirender di lebar 360
    await tester.scrollUntilVisible(
      find.text('Fakta kunci (1)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Fakta kunci (1)'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Penilaian AI hanya usulan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('selain superadmin tidak bisa memakai halaman', (tester) async {
    final service = await _openPage(tester, 'admin');
    expect(find.text('Halaman ini khusus superadmin.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(service.calls, isEmpty);
  });

  for (final (role, visible) in [('superadmin', true), ('user', false)]) {
    testWidgets('menu Screening di Settings untuk $role: $visible', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(500, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final auth = await _signedIn(tester, role);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(
              value: ThemeController(ThemeMode.light),
            ),
            ChangeNotifierProvider.value(value: auth),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      expect(
        find.text('Screening Berita (AI)'),
        visible ? findsOneWidget : findsNothing,
      );
    });
  }
}
