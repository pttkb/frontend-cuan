import 'package:cuan_app/data/services/live_socket.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_web_socket.dart';

void main() {
  final Uri uri = Uri.parse('ws://tes/ws/prices?symbols=BBCA');

  Future<void> wait(WidgetTester tester, int seconds) =>
      tester.pump(Duration(seconds: seconds));

  testWidgets('tersambung, meneruskan pesan JSON map, mengabaikan teks rusak',
      (WidgetTester tester) async {
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);
    final List<Map<String, dynamic>> got = <Map<String, dynamic>>[];
    socket.messages.listen(got.add);

    expect(socket.status.value, LiveStatus.connecting);
    expect(connect.sockets.single.uri, uri);
    connect.last.accept();
    await tester.pump();
    expect(socket.status.value, LiveStatus.connected);

    connect.last.serverSend('{"type":"tick","data":{}}');
    connect.last.serverSend('bukan json');
    connect.last.serverSend('[1,2]');
    await tester.pump();
    expect(got, <Map<String, dynamic>>[
      <String, dynamic>{'type': 'tick', 'data': <String, dynamic>{}},
    ]);

    // Tanpa `await sub.cancel()`: di testWidgets itu membuat tes menggantung setelah selesai.
    socket.close();
  });

  testWidgets('putus: jeda 1, 2, 4, 8, 16, 30, 30 detik; kembali 1 detik '
      'setelah pesan pertama', (WidgetTester tester) async {
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);
    connect.last.accept();
    await tester.pump();

    connect.last.serverClose();
    await tester.pump();
    expect(socket.status.value, LiveStatus.retrying);

    for (final int delay in <int>[1, 2, 4, 8, 16, 30, 30]) {
      final int before = connect.sockets.length;
      await wait(tester, delay - 1);
      expect(connect.sockets.length, before, reason: 'belum lewat $delay s');
      await wait(tester, 1);
      expect(connect.sockets.length, before + 1, reason: 'jeda $delay s');
      connect.last.failConnect();
      await tester.pump();
    }

    // Tersambung dan menerima pesan -> putus berikutnya kembali 1 detik
    await wait(tester, 30);
    connect.last.accept();
    connect.last.serverSend('{"type":"tick"}');
    await tester.pump();
    connect.last.serverClose();
    await tester.pump();
    final int before = connect.sockets.length;
    await wait(tester, 1);
    expect(connect.sockets.length, before + 1);

    socket.close();
  });

  testWidgets('server menerima lalu langsung menutup: jeda tetap naik',
      (WidgetTester tester) async {
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);
    for (final int delay in <int>[1, 2, 4, 8]) {
      connect.last.accept();
      await tester.pump();
      connect.last.serverClose();
      await tester.pump();
      final int before = connect.sockets.length;
      await wait(tester, delay - 1);
      expect(connect.sockets.length, before, reason: 'belum lewat $delay s');
      await wait(tester, 1);
      expect(connect.sockets.length, before + 1, reason: 'jeda $delay s');
    }
    socket.close();
  });

  testWidgets('pesan error dan teks rusak tidak mengembalikan jeda, data harga iya',
      (WidgetTester tester) async {
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);

    Future<void> replyThenClose(String message) async {
      connect.last.accept();
      connect.last.serverSend(message);
      await tester.pump();
      expect(socket.status.value, LiveStatus.connected);
      connect.last.serverClose();
      await tester.pump();
    }

    const String error = '{"type":"error","message":"x"}';
    await replyThenClose(error);
    await wait(tester, 1);
    expect(connect.sockets.length, 2);

    await replyThenClose(error);
    await wait(tester, 1);
    expect(connect.sockets.length, 2, reason: 'jeda kedua 2 detik');
    await wait(tester, 1);
    expect(connect.sockets.length, 3);

    await replyThenClose('{"type":"tick","data":{}}');
    await wait(tester, 1);
    expect(connect.sockets.length, 4, reason: 'setelah data harga: kembali 1 detik');

    await replyThenClose('bukan json');
    await wait(tester, 1);
    expect(connect.sockets.length, 4, reason: 'teks rusak: jeda tetap naik ke 2 detik');
    await wait(tester, 1);
    expect(connect.sockets.length, 5);

    socket.close();
  });

  testWidgets('percobaan yang tidak dijawab 10 detik ditutup lalu dicoba lagi', (
    WidgetTester tester,
  ) async {
    // Server tidak bisa dijangkau: connect menggantung (di emulator ±130 detik), bukan ditolak.
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);

    await wait(tester, 9);
    expect(connect.sockets.length, 1);
    expect(connect.sockets.first.closedByClient, isFalse);
    await wait(tester, 1);
    expect(connect.sockets.first.closedByClient, isTrue);
    expect(socket.status.value, LiveStatus.offline);

    await wait(tester, 1); // jeda pertama
    expect(connect.sockets.length, 2);
    connect.last.accept();
    await tester.pump();
    expect(socket.status.value, LiveStatus.connected);

    // Koneksi yang sudah tersambung tidak ikut diputus batas waktu itu.
    await wait(tester, 15);
    expect(connect.sockets.length, 2);
    expect(connect.last.closedByClient, isFalse);
    socket.close();
  });

  testWidgets('offline hanya setelah 5 detik tidak tersambung',
      (WidgetTester tester) async {
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);
    connect.last.accept();
    await tester.pump();

    connect.last.serverClose();
    await tester.pump();
    await wait(tester, 4);
    expect(socket.status.value, LiveStatus.retrying);
    await wait(tester, 1);
    expect(socket.status.value, LiveStatus.offline);

    await wait(tester, 30);
    connect.last.accept();
    await tester.pump();
    expect(socket.status.value, LiveStatus.connected);
    socket.close();
  });

  testWidgets('tidak pernah tersambung 5 detik -> offline',
      (WidgetTester tester) async {
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);
    await wait(tester, 4);
    expect(socket.status.value, LiveStatus.connecting);
    await wait(tester, 1);
    expect(socket.status.value, LiveStatus.offline);
    socket.close();
  });

  group('putus lama (30 detik) -> stale', () {
    /// [seconds] detik tanpa sambungan: setiap percobaan langsung ditolak.
    Future<void> refuse(WidgetTester tester, FakeConnector connect, int seconds) async {
      for (int i = 0; i < seconds; i++) {
        connect.last.failConnect();
        await wait(tester, 1);
      }
    }

    testWidgets('bertahan sampai tersambung, lalu putus berikutnya dihitung dari awal',
        (WidgetTester tester) async {
      final FakeConnector connect = FakeConnector();
      final LiveSocket socket = LiveSocket(uri, connect: connect.call);
      final List<LiveStatus> seen = <LiveStatus>[];
      socket.status.addListener(() => seen.add(socket.status.value));

      for (int outage = 0; outage < 2; outage++) {
        connect.last.accept();
        await tester.pump();
        expect(socket.status.value, LiveStatus.connected);
        seen.clear();

        connect.last.serverClose();
        await tester.pump();
        await refuse(tester, connect, 29);
        expect(seen, <LiveStatus>[LiveStatus.retrying, LiveStatus.offline]);
        await refuse(tester, connect, 1);
        expect(socket.status.value, LiveStatus.stale);
        await refuse(tester, connect, 90);
        expect(seen, <LiveStatus>[LiveStatus.retrying, LiveStatus.offline, LiveStatus.stale],
            reason: 'percobaan yang gagal tidak mengubah status lagi');

        final int tried = connect.sockets.length;
        while (connect.sockets.length == tried) {
          await wait(tester, 1);
        }
      }
      socket.close();
    });

    testWidgets('tidak pernah tersambung', (WidgetTester tester) async {
      final FakeConnector connect = FakeConnector();
      final LiveSocket socket = LiveSocket(uri, connect: connect.call);
      await wait(tester, 29); // percobaan menggantung, bukan ditolak
      expect(socket.status.value, LiveStatus.offline);
      await wait(tester, 1);
      expect(socket.status.value, LiveStatus.stale);
      socket.close();
    });

    testWidgets('app di background tidak dihitung; kembali = dihitung dari awal',
        (WidgetTester tester) async {
      final FakeConnector connect = FakeConnector();
      final LiveSocket socket = LiveSocket(uri, connect: connect.call);
      await refuse(tester, connect, 20);
      expect(socket.status.value, LiveStatus.offline);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await wait(tester, 120);
      expect(socket.status.value, LiveStatus.offline);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await refuse(tester, connect, 29);
      expect(socket.status.value, LiveStatus.offline);
      await refuse(tester, connect, 1);
      expect(socket.status.value, LiveStatus.stale);
      socket.close();
    });
  });

  test('isOffline: putus yang sudah perlu diberitahukan ke user', () {
    expect(LiveStatus.values.where((LiveStatus s) => s.isOffline),
        <LiveStatus>[LiveStatus.offline, LiveStatus.stale]);
  });

  testWidgets('background menutup koneksi; kembali langsung menyambung',
      (WidgetTester tester) async {
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);
    connect.last.accept();
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(connect.last.closedByClient, isTrue);
    await wait(tester, 120);
    expect(connect.sockets.length, 1, reason: 'tidak menyambung di background');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(connect.sockets.length, 2, reason: 'langsung menyambung, tanpa jeda');
    await wait(tester, 4);
    expect(socket.status.value, isNot(LiveStatus.offline));
    await wait(tester, 1);
    expect(socket.status.value, LiveStatus.offline);
    connect.last.accept();
    await tester.pump();
    expect(socket.status.value, LiveStatus.connected);
    socket.close();
  });

  testWidgets('close: tidak menyambung ulang dan stream selesai',
      (WidgetTester tester) async {
    final FakeConnector connect = FakeConnector();
    final LiveSocket socket = LiveSocket(uri, connect: connect.call);
    bool done = false;
    socket.messages.listen((_) {}, onDone: () => done = true);
    connect.last.accept();
    await tester.pump();

    socket.close();
    await tester.pump();
    expect(connect.last.closedByClient, isTrue);
    expect(done, isTrue);
    await wait(tester, 60);
    expect(connect.sockets.length, 1);
  });
}
