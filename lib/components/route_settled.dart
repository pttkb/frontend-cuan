import 'dart:async';

import 'package:flutter/widgets.dart';

/// Selesai saat route milik [context] sedang tidak bertransisi: animasi
/// masuknya sudah selesai, dan tidak ada halaman lain yang sedang masuk atau
/// keluar di atasnya.
///
/// Dipakai untuk menunda kerja berat (memuat data yang memicu build ulang
/// halaman besar, membuat WebView) sampai animasi pindah halaman selesai,
/// supaya animasinya tidak patah-patah.
Future<void> routeSettled(BuildContext context) {
  final route = ModalRoute.of(context);
  final a = route?.animation, s = route?.secondaryAnimation;
  bool settled() =>
      (a == null || a.isCompleted || a.isDismissed) &&
      (s == null || s.isCompleted || s.isDismissed);
  if (settled()) return Future.value();

  final done = Completer<void>();
  void listener(AnimationStatus _) {
    if (done.isCompleted || !settled()) return;
    a?.removeStatusListener(listener);
    s?.removeStatusListener(listener);
    done.complete();
  }

  a?.addStatusListener(listener);
  s?.addStatusListener(listener);
  return done.future;
}
