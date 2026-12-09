import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/lesson.dart';
import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/pages/screen/lessons_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _lesson = Lesson(
  title: 'Kelas Dasar',
  cover: '',
  tag: 'Basic',
  category: 'Basic',
  level: 'Beginner',
);

final _v2 = VblPlaylistVideoItem(
  videoId: 'v2',
  title: 'Part dua',
  duration: 90,
  sequence: 2,
);

Route<dynamic> _routes(RouteSettings s) {
  final a = s.arguments as Map<String, dynamic>?;
  return MaterialPageRoute(
    settings: s,
    builder: (context) => switch (s.name) {
      AppRoutes.lessons => Scaffold(
        body: Column(
          children: [
            Text('lessons ${a!['videoId']} part ${a['part']}'),
            TextButton(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.listVideo),
              child: const Text('daftar'),
            ),
          ],
        ),
      ),
      AppRoutes.listVideo => Scaffold(
        body: TextButton(
          onPressed: () => openLessonPart(
            context,
            lesson: _lesson,
            playlistId: 'pl',
            video: _v2,
          ),
          child: const Text('buka v2'),
        ),
      ),
      _ => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.pushNamed(
            context,
            AppRoutes.lessons,
            arguments: {'videoId': 'v1', 'part': 1},
          ),
          child: const Text('detail'),
        ),
      ),
    },
  );
}

void main() {
  testWidgets('pindah part dari daftar part: Lessons lama dan daftar dibuang', (
    t,
  ) async {
    await t.pumpWidget(MaterialApp(onGenerateRoute: _routes));
    await t.tap(find.text('detail'));
    await t.pumpAndSettle();
    await t.tap(find.text('daftar'));
    await t.pumpAndSettle();
    await t.tap(find.text('buka v2'));
    await t.pumpAndSettle();
    expect(find.text('lessons v2 part 2'), findsOneWidget);

    // satu kali kembali langsung ke detail playlist (tidak menumpuk)
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.pop();
    await t.pumpAndSettle();
    expect(find.text('detail'), findsOneWidget);
    expect(nav.canPop(), isFalse);
  });
}
