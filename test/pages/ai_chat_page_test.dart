import 'dart:convert';
import 'dart:typed_data';

import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/model/chat_models.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/chat_service.dart';
import 'package:cuan_app/pages/menu/settings_page.dart';
import 'package:cuan_app/pages/screen/ai_chat_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/chat_provider.dart';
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

Map<String, dynamic> _turn(String id, String question, String status, {bool saved = false}) => {
  'turn_id': id,
  'question': question,
  'status': status,
  // daftar sengaja mulai dari 2 dan menempel pada paragraf, seperti jawaban asli
  'answer': status == 'done'
      ? 'Ada **satu berita** yang layak.\n\n![rahasia](https://jahat.test/x.png)\n\n'
            '**Berita Invezgo**\n2. **BRI** pelunasan rutin.\n3. **KUR** kegiatan edukasi.'
      : null,
  'tools': status == 'done'
      ? [
          {'server': 'invezgo', 'name': 'news', 'error': false},
          {'server': 'invezgo', 'name': 'news', 'error': false},
          {'server': 'cuan', 'name': 'fundamental_database', 'error': true},
        ]
      : [],
  'proposals': status == 'done'
      ? [
          {
            'ticker': 'WIFI',
            'judul': 'Contoh judul berita yang cukup panjang untuk diuji di layar sempit',
            'sumber': 'invezgo_news',
            'tanggal': '2026-12-01T09:30:00',
            'penilaian': 'berpengaruh',
            'alasan': 'Berpengaruh ke pendapatan.',
            'url': 'https://www.idx.id/contoh.pdf',
            'saved': false,
          },
          {
            'ticker': 'WIFI',
            'judul': 'Saham menguat pada sesi pertama',
            'sumber': 'idx_channel',
            'tanggal': '2026-12-01T08:15:00',
            'penilaian': 'bias',
            'alasan': 'Hanya pergerakan harga.',
            'saved': saved,
          },
        ]
      : [],
  'cost_usd': status == 'done' ? 0.074 : null,
};

class _FakeService implements ChatService {
  final calls = <String>[];
  final turns = <Map<String, dynamic>>[];

  ChatThread _thread() => ChatThread.fromJson({
    'chat_id': 'c1',
    'title': 'Cek berita WIFI',
    'total_cost_usd': 0.074,
    'turns': turns,
  });

  void _add(String question) =>
      turns.add(_turn('t${turns.length + 1}', question, 'running'));

  @override
  Future<ChatThread> start(String message) async {
    calls.add('start $message');
    turns.clear();
    _add(message);
    return _thread();
  }

  @override
  Future<ChatThread> send(String chatId, String message) async {
    calls.add('send $chatId $message');
    _add(message);
    return _thread();
  }

  @override
  Future<ChatThread> fetch(String chatId) async {
    calls.add('fetch $chatId');
    final last = turns.isEmpty ? null : turns.last;
    if (last == null) {
      turns.add(_turn('t1', 'Pertanyaan lama', 'done'));
    } else if (last['status'] == 'running') {
      turns.last = _turn(last['turn_id'] as String, last['question'] as String, 'done');
    }
    return _thread();
  }

  @override
  Future<ChatThread> saveProposal(String turnId, int index) async {
    calls.add('save $turnId $index');
    turns.last = _turn(turnId, turns.last['question'] as String, 'done', saved: true);
    return _thread();
  }

  @override
  Future<List<ChatSummary>> history() async {
    calls.add('history');
    return const [ChatSummary(id: 'c1', title: 'Percakapan kemarin')];
  }
}

Future<AuthProvider> _signedIn(WidgetTester tester, String role) async {
  final storage = _FakeStorage();
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))
    ..httpClientAdapter = _MeServer(role);
  final auth = AuthProvider(storage, authService: AuthService.withDio(dio, storage));
  await tester.runAsync(auth.bootstrap);
  return auth;
}

Future<_FakeService> _openPage(
  WidgetTester tester,
  String role, {
  Size size = const Size(500, 1600),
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
          create: (_) => ChatProvider(
            service,
            pollInterval: const Duration(milliseconds: 100),
          ),
        ),
      ],
      child: const MaterialApp(home: AiChatPage()),
    ),
  );
  return service;
}

Future<void> _ask(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byTooltip('Kirim'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

Future<void> _answered(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('superadmin: bertanya, jawaban & tool tampil, simpan usulan', (tester) async {
    final service = await _openPage(tester, 'superadmin');
    expect(find.text('Tanyakan apa saja soal saham'), findsOneWidget);
    await tester.tap(find.textContaining('Bandingkan dividen'));
    await tester.pump();
    expect(find.widgetWithText(TextField, 'Bandingkan dividen BBCA dan BBRI'), findsOneWidget);

    await _ask(tester, 'Cek berita WIFI');
    expect(service.calls, ['start Cek berita WIFI']);
    expect(find.text('Mencari data dan menyusun jawaban…'), findsOneWidget);
    // selama menunggu, tombol kirim mati; kolom sudah kosong
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send_rounded)).onPressed, isNull);

    await _answered(tester);
    expect(find.textContaining('satu berita', findRichText: true), findsWidgets);
    expect(find.textContaining('[gambar tidak ditampilkan] rahasia', findRichText: true), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.text('Invezgo: news'), findsOneWidget);
    expect(find.text('Database: fundamental (gagal)'), findsOneWidget);
    expect(find.textContaining('Berita Invezgo · 01/12/26 09:30'), findsOneWidget);
    expect(find.textContaining(r'Biaya ±US$0.07'), findsOneWidget);
    // daftar bernomor yang mulai dari 2 tampil sebagai daftar, bukan menyatu dalam paragraf
    expect(find.text('2.'), findsOneWidget);
    expect(find.text('3.'), findsOneWidget);

    // semua berita yang dinilai punya kartu berlabel dan tombol Simpan, termasuk yang bias
    expect(find.textContaining('Berita yang dinilai (2)'), findsOneWidget);
    expect(find.text('BERPENGARUH'), findsOneWidget);
    expect(find.text('BIAS'), findsOneWidget);
    expect(find.text('Simpan'), findsNWidgets(2));

    await tester.tap(find.text('Simpan').last);
    await tester.pumpAndSettle();
    expect(service.calls.last, 'save t1 1');
    expect(find.text('Tersimpan ✓'), findsOneWidget);
    expect(find.text('Simpan'), findsOneWidget);
  });

  testWidgets('kartu versi lama tanpa penilaian tetap tampil', (tester) async {
    await tester.binding.setSurfaceSize(const Size(500, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final auth = await _signedIn(tester, 'superadmin');
    final service = _FakeService();
    service.turns.add(
      _turn('t1', 'Lama', 'done')
        ..['proposals'] = [
          {
            'ticker': 'BBRI',
            'judul': 'Usulan dari versi lama',
            'sumber': 'idx_disclosure',
            'tanggal': '2026-11-27T14:33:18',
            'alasan': 'Catatan lama.',
            'saved': true,
          },
        ],
    );
    final provider = ChatProvider(service);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: provider),
        ],
        child: const MaterialApp(home: AiChatPage()),
      ),
    );
    await provider.open('c1');
    await tester.pumpAndSettle();
    expect(find.text('USULAN'), findsOneWidget);
    expect(find.textContaining('Keterbukaan IDX · 27/11/26 14:33'), findsOneWidget);
    expect(find.text('Tersimpan ✓'), findsOneWidget);
  });

  testWidgets('pertanyaan lanjutan, chat baru, dan riwayat', (tester) async {
    final service = await _openPage(tester, 'superadmin');
    await _ask(tester, 'Pertama');
    await _answered(tester);
    await _ask(tester, 'Kedua');
    await _answered(tester);
    expect(service.calls, containsAllInOrder(['start Pertama', 'send c1 Kedua']));

    await tester.tap(find.byTooltip('Chat baru'));
    await tester.pumpAndSettle();
    expect(find.text('Tanyakan apa saja soal saham'), findsOneWidget);

    service.turns.clear();
    await tester.tap(find.byTooltip('Riwayat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Percakapan kemarin'));
    await tester.pumpAndSettle();
    expect(service.calls.sublist(service.calls.length - 2), ['history', 'fetch c1']);
    expect(find.text('Pertanyaan lama'), findsOneWidget);
  });

  testWidgets('layar HP sempit: jawaban panjang tanpa overflow', (tester) async {
    await _openPage(tester, 'superadmin', size: const Size(360, 640));
    await _ask(tester, 'Pertanyaan panjang ' * 12);
    await _answered(tester);
    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('selain superadmin tidak bisa memakai chat', (tester) async {
    final service = await _openPage(tester, 'admin');
    expect(find.text('Halaman ini khusus superadmin.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(service.calls, isEmpty);
  });

  for (final (role, visible) in [('superadmin', true), ('admin', false)]) {
    testWidgets('menu Chat AI di Settings untuk $role: $visible', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final auth = await _signedIn(tester, role);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: ThemeController(ThemeMode.light)),
            ChangeNotifierProvider.value(value: auth),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      expect(find.text('Chat AI'), visible ? findsOneWidget : findsNothing);
    });
  }
}
