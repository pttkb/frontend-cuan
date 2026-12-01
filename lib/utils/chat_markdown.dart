final _numberedItem = RegExp(r'^ {0,3}\d{1,3}[.)] +\S');

/// Sisipkan baris kosong sebelum daftar bernomor yang menempel pada paragraf.
///
/// Markdown hanya mengizinkan daftar bernomor memotong paragraf bila dimulai dari angka 1, sehingga
/// teks seperti "Berita Invezgo\n2. ...\n3. ..." tampil menyatu sebagai satu paragraf. Blok kode
/// (``` atau ~~~) tidak disentuh.
String separateNumberedLists(String text) {
  final out = <String>[];
  var inFence = false;
  var inList = false;
  for (final line in text.split('\n')) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      inFence = !inFence;
      inList = false;
    } else if (!inFence) {
      final afterBlank = out.isEmpty || out.last.trim().isEmpty;
      if (_numberedItem.hasMatch(line)) {
        if (!inList && !afterBlank) out.add('');
        inList = true;
      } else if (afterBlank && trimmed.isNotEmpty && trimmed == line) {
        inList = false; // paragraf baru setelah baris kosong mengakhiri daftar
      }
    }
    out.add(line);
  }
  return out.join('\n');
}
