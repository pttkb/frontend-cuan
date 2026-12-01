import 'package:cuan_app/utils/chat_markdown.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('daftar yang tidak mulai dari 1 dipisah dari paragraf di atasnya', () {
    expect(
      separateNumberedLists('**Berita Invezgo**\n2. Satu\n3. Dua\n\nKesimpulan'),
      '**Berita Invezgo**\n\n2. Satu\n3. Dua\n\nKesimpulan',
    );
  });

  test('daftar yang sudah benar dan teks biasa tidak diubah', () {
    const ok = 'Pembuka\n\n1. Satu\n   lanjutan\n2. Dua\n\nPenutup 3. bukan daftar';
    expect(separateNumberedLists(ok), ok);
    expect(separateNumberedLists('Tanpa daftar.\nBaris kedua.'), 'Tanpa daftar.\nBaris kedua.');
    expect(separateNumberedLists(''), '');
  });

  test('baris lanjutan tanpa indentasi tidak memecah daftar', () {
    const text = 'Judul\n\n2. Satu\nlanjutan\n3. Dua';
    expect(separateNumberedLists(text), text);
  });

  test('tahun di awal baris dan isi blok kode tidak dianggap daftar', () {
    const year = 'Laba naik pada\n2026. Lalu turun.';
    expect(separateNumberedLists(year), year);
    const code = 'Contoh:\n```\nteks\n2. tetap\n```';
    expect(separateNumberedLists(code), code);
  });

  test('daftar kedua setelah paragraf baru ikut dipisah', () {
    expect(
      separateNumberedLists('A\n\n1. x\n\nParagraf\n4. y'),
      'A\n\n1. x\n\nParagraf\n\n4. y',
    );
  });
}
