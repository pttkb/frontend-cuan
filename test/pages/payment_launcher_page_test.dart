import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/model/checkout_response.dart';
import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/data/services/checkout_service.dart';
import 'package:cuan_app/data/services/qris_service.dart';
import 'package:cuan_app/data/services/users_service.dart';
import 'package:cuan_app/pages/payments/payment_launcher_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

const String _detail = 'Kamu sudah member seumur hidup. Tidak perlu membayar lagi.';

/// Checkout selalu ditolak: status ke-n dipakai pada pemanggilan ke-n (yang terakhir diulang).
class _FakeCheckout implements CheckoutService {
  _FakeCheckout(this.statuses);

  final List<int> statuses;
  int n = 0;

  @override
  Future<CheckoutResponse> checkout({
    String? packageCode,
    String? journalId,
    int validTime = 9000,
    bool reuseIfPending = true,
  }) async {
    final int status = statuses[n < statuses.length ? n : statuses.length - 1];
    n++;
    final RequestOptions request = RequestOptions(path: '/checkout');
    throw DioException.badResponse(
      statusCode: status,
      requestOptions: request,
      response: Response<Object?>(
        requestOptions: request,
        statusCode: status,
        data: <String, dynamic>{'detail': _detail},
      ),
    );
  }
}

class _NoQris implements QrisService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoStorage extends TokenStorage {}

class _FakeUsers implements UsersService {
  int meCalls = 0;
  bool fail = false;

  @override
  Future<MeResponse> me() async {
    meCalls++;
    if (fail) throw Exception('offline');
    return MeResponse.fromJson(<String, dynamic>{
      'name': 'Albert',
      'email': 'a@b.c',
      'role': 'user',
      'is_member': true,
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Env {
  _Env(List<int> statuses) : checkout = _FakeCheckout(statuses);

  final _FakeCheckout checkout;
  final _FakeUsers users = _FakeUsers();

  /// Hasil halaman pembayaran setelah ditutup.
  final List<bool?> results = <bool?>[];
  late final QrisProvider qris = QrisProvider(checkout, _NoQris());
  late final AuthProvider auth = AuthProvider(
    _NoStorage(),
    authService: AuthService.withDio(Dio(), _NoStorage()),
    usersService: users,
  );
}

Future<void> _frames(WidgetTester t, int ms) async {
  for (int e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _open(WidgetTester t, _Env env) async {
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<QrisProvider>.value(value: env.qris),
        ChangeNotifierProvider<AuthProvider>.value(value: env.auth),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: TextButton(
              onPressed: () async => env.results.add(
                await Navigator.push<bool>(
                  context,
                  MaterialPageRoute<bool>(builder: (_) => const PaymentLauncherPage()),
                ),
              ),
              child: const Text('Bayar'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('Bayar'));
  await _frames(t, 1000);
}

void main() {
  void expectMemberView(_Env env) {
    expect(find.text('Kamu sudah member'), findsOneWidget);
    expect(find.text(_detail), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
    expect(find.text('Coba lagi'), findsNothing);
    expect(find.text('Menyiapkan Pembayaran'), findsNothing);
    expect(env.users.meCalls, 1);
  }

  testWidgets('sudah member seumur hidup: status member, hanya tombol Kembali', (
    WidgetTester t,
  ) async {
    final _Env env = _Env(<int>[409]);
    await _open(t, env);
    expectMemberView(env);
    expect(env.auth.me?.isMember, isTrue, reason: 'status member di app ikut diperbarui');

    await t.tap(find.text('Kembali'));
    await _frames(t, 600);
    expect(env.results, <bool?>[true], reason: 'pemanggil memuat ulang isi khusus member');
    expect(env.checkout.n, 1);
  });

  for (final (String name, Future<void> Function(WidgetTester) back) in [
    ('tombol back HP', (WidgetTester t) async => t.binding.handlePopRoute()),
    ('panah di atas', (WidgetTester t) => t.pageBack()),
  ]) {
    testWidgets('sudah member, keluar lewat $name: pemanggil tetap diberi tahu', (
      WidgetTester t,
    ) async {
      final _Env env = _Env(<int>[409]);
      await _open(t, env);
      expectMemberView(env);

      await back(t);
      await _frames(t, 600);
      expect(env.results, <bool?>[true]);
      expect(find.byType(PaymentLauncherPage), findsNothing);
    });
  }

  testWidgets('profil gagal dimuat ulang: pesannya tetap tampil', (WidgetTester t) async {
    final _Env env = _Env(<int>[409])..users.fail = true;
    await _open(t, env);
    expectMemberView(env);
  });

  testWidgets('galat lain: Coba lagi tetap ada', (WidgetTester t) async {
    final _Env env = _Env(<int>[500, 409]);
    await _open(t, env);
    expect(find.text('Pembayaran belum bisa disiapkan'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(find.text('Kembali'), findsOneWidget);
    expect(find.text('Kamu sudah member'), findsNothing);
    expect(env.users.meCalls, 0);

    // Coba lagi dijawab 409: berganti ke status member.
    await t.tap(find.text('Coba lagi'));
    await _frames(t, 1000);
    expectMemberView(env);
  });

  testWidgets('galat lain lalu keluar: bukan member', (WidgetTester t) async {
    final _Env env = _Env(<int>[500]);
    await _open(t, env);
    await t.tap(find.text('Kembali'));
    await _frames(t, 600);
    expect(env.results, <bool?>[false]);

    await t.tap(find.text('Bayar'));
    await _frames(t, 1000);
    expect(find.text('Pembayaran belum bisa disiapkan'), findsOneWidget);
    await t.binding.handlePopRoute();
    await _frames(t, 600);
    expect(env.results, <bool?>[false, null]);
  });
}
