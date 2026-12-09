import 'dart:async';

import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/model/lesson.dart';
import 'package:cuan_app/pages/screen/lessons_page.dart';
import 'package:cuan_app/pages/screen/video_detail_page.dart';
import 'package:cuan_app/pages/screen/video_list_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/vbl_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/fake_vbl_service.dart';

const _lesson = Lesson(
  title: 'Kelas Dasar',
  cover: '',
  tag: 'Basic',
  category: 'Basic',
  level: 'Beginner',
);

/// Label ikon centang ikut dibacakan bersama kartunya ("Selesai, Part 1 | ...").
final _done = RegExp('Selesai');

Future<void> _frames(WidgetTester t, int ms) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _open(
  WidgetTester t,
  FakeVblService svc, {
  Widget home = const VideoDetailPage(lesson: _lesson, playlistId: 'pl'),
}) async {
  // font tes (Ahem) jauh lebih lebar dari font asli: baris progres butuh layar lebar
  await t.binding.setSurfaceSize(const Size(640, 1400));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => VblProvider(svc)),
        ChangeNotifierProvider(create: (_) => AuthProvider(TokenStorage())),
      ],
      child: MaterialApp(theme: AppTheme.light, home: home),
    ),
  );
  await _frames(t, 600);
}

void main() {
  testWidgets('part yang sudah selesai diberi centang', (t) async {
    await _open(t, FakeVblService(completed: ['v1']));
    expect(find.bySemanticsLabel(_done), findsOneWidget);
    expect(find.text('In Progress'), findsOneWidget); // 50%
  });

  testWidgets('progres 0%: tanpa chip In Progress dan tanpa centang', (
    t,
  ) async {
    await _open(t, FakeVblService());
    expect(find.text('In Progress'), findsNothing);
    expect(find.bySemanticsLabel(_done), findsNothing);
  });

  testWidgets('kembali dari Lessons: progres playlist dimuat ulang', (t) async {
    final svc = FakeVblService();
    await _open(t, svc);
    final before = svc.progressCalls;
    svc.completed = ['v1'];

    await t.tap(find.text('Part 1 | Video v1'));
    await _frames(t, 800);
    expect(find.byType(LessonsPage), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await _frames(t, 800);

    expect(svc.progressCalls, greaterThan(before));
    expect(find.bySemanticsLabel(_done), findsOneWidget);
  });

  testWidgets('daftar part: centang dari progres playlist', (t) async {
    final svc = FakeVblService(completed: ['v2']);
    await _open(
      t,
      svc,
      home: const VideoListPage(lesson: _lesson, playlistId: 'pl'),
    );
    expect(svc.progressCalls, 1);
    expect(find.bySemanticsLabel(_done), findsOneWidget);
  });

  testWidgets('daftar part: part playlist lain tidak tampil selama memuat', (
    t,
  ) async {
    final svc = FakeVblService(videos: [part('o1', 1, title: 'Part lain')]);
    final vbl = VblProvider(svc);
    await vbl.fetchDetail('lain'); // playlist yang dibuka sebelumnya
    svc.videos = [part('v1', 1)];
    final gate = svc.detailGate = Completer<void>();

    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: vbl),
          ChangeNotifierProvider(create: (_) => AuthProvider(TokenStorage())),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const VideoListPage(lesson: _lesson, playlistId: 'pl'),
        ),
      ),
    );
    await _frames(t, 200);
    expect(find.textContaining('Part lain', findRichText: true), findsNothing);

    gate.complete();
    await _frames(t, 200);
    expect(find.textContaining('Video v1', findRichText: true), findsOneWidget);
  });
}
