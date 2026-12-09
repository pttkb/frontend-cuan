import 'package:cuan_app/controllers/drawing_echo_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final List<Map<String, dynamic>> lines = <Map<String, dynamic>>[
    <String, dynamic>{'id': 'h1'},
  ];

  test('daftar yang baru dikirim chart tidak dikirim balik', () {
    final DrawingEchoGuard guard = DrawingEchoGuard()..received(lines);
    expect(guard.shouldPush(const <Map<String, dynamic>>[], lines), isFalse);
  });

  test('hapus semua lalu urungkan: daftar yang dipulihkan dikirim lagi ke chart', () {
    final DrawingEchoGuard guard = DrawingEchoGuard()..received(lines);
    // Hapus semua dari Dart
    expect(guard.shouldPush(lines, const <Map<String, dynamic>>[]), isTrue);
    // Urungkan: isinya sama dengan kiriman terakhir chart, tetap harus dikirim
    expect(guard.shouldPush(const <Map<String, dynamic>>[], lines), isTrue);
  });

  test('daftar tidak berubah -> tidak dikirim', () {
    final DrawingEchoGuard guard = DrawingEchoGuard();
    expect(guard.shouldPush(lines, lines), isFalse);
  });
}
