import 'package:cuan_app/components/retry_on_reconnect.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int retries;

  setUp(() => retries = 0);

  Future<void> show(WidgetTester t, {required bool connected, required bool failed}) =>
      t.pumpWidget(
        RetryOnReconnect(
          connected: connected,
          failed: failed,
          onRetry: () => retries++,
          child: const SizedBox(),
        ),
      );

  testWidgets('gagal saat putus: dimuat ulang begitu tersambung', (t) async {
    await show(t, connected: false, failed: false);
    await show(t, connected: false, failed: true);
    expect(retries, 0);
    await show(t, connected: true, failed: true);
    expect(retries, 1);
  });

  testWidgets('gagal lagi: menunggu sambungan berikutnya', (t) async {
    await show(t, connected: false, failed: true);
    await show(t, connected: true, failed: true);
    await show(t, connected: true, failed: false); // sedang dimuat ulang
    await show(t, connected: true, failed: true);
    await show(t, connected: true, failed: true);
    expect(retries, 1);

    await show(t, connected: false, failed: true);
    expect(retries, 1);
    await show(t, connected: true, failed: true);
    expect(retries, 2);
  });

  testWidgets('gagalnya baru ketahuan sesudah tersambung: tetap dimuat ulang', (t) async {
    await show(t, connected: false, failed: false);
    await show(t, connected: true, failed: false);
    await show(t, connected: true, failed: false);
    expect(retries, 0);
    await show(t, connected: true, failed: true);
    expect(retries, 1);
  });

  testWidgets('sudah tersambung sejak dibuka: gagal pertama dimuat ulang sekali', (t) async {
    await show(t, connected: true, failed: false);
    await show(t, connected: true, failed: true);
    await show(t, connected: true, failed: true);
    expect(retries, 1);
  });

  testWidgets('putus lagi sebelum sempat gagal: menunggu tersambung', (t) async {
    await show(t, connected: true, failed: false);
    await show(t, connected: false, failed: false);
    await show(t, connected: false, failed: true);
    expect(retries, 0);
  });

  testWidgets('tidak gagal: tersambung lagi tidak memuat ulang', (t) async {
    await show(t, connected: false, failed: false);
    await show(t, connected: true, failed: false);
    expect(retries, 0);
  });
}
