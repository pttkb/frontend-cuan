import 'package:cuan_app/components/session_ended_listener.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/core/session_events.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeQris extends ChangeNotifier implements QrisProvider {
  int resets = 0;

  @override
  void reset() => resets++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_FakeQris> _app(WidgetTester t) async {
  final qris = _FakeQris();
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider(TokenStorage())),
        ChangeNotifierProvider<QrisProvider>.value(value: qris),
      ],
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        home: const Scaffold(body: Text('DASHBOARD')),
        routes: {
          AppRoutes.login: (_) => const Scaffold(body: Text('HALAMAN MASUK')),
        },
        builder: (context, child) => SessionEndedListener(child: child!),
      ),
    ),
  );
  return qris;
}

void main() {
  testWidgets('dikeluarkan karena batas device: ke Masuk + pesan', (t) async {
    final qris = await _app(t);
    SessionEvents.emit(const SessionEnded('device_limit'));
    await t.pumpAndSettle();
    expect(find.text('HALAMAN MASUK'), findsOneWidget);
    expect(find.text('DASHBOARD'), findsNothing);
    expect(find.text('Akunmu masuk di perangkat lain'), findsOneWidget);
    expect(find.textContaining('perangkat lain'), findsWidgets);
    expect(qris.resets, 1);

    await t.tap(find.text('Mengerti'));
    await t.pumpAndSettle();
    expect(find.text('Akunmu masuk di perangkat lain'), findsNothing);
    expect(find.text('HALAMAN MASUK'), findsOneWidget);
  });

  testWidgets('beberapa request gagal bersamaan: satu pesan saja', (t) async {
    await _app(t);
    SessionEvents.emit(const SessionEnded(null));
    SessionEvents.emit(const SessionEnded(null));
    SessionEvents.emit(const SessionEnded('device_limit'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Sesi berakhir'), findsOneWidget);
  });
}
