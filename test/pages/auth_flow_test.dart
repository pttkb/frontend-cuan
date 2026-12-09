import 'dart:convert';
import 'dart:typed_data';

import 'package:cuan_app/components/auth_banners.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/pages/launch/forgot_password_page.dart';
import 'package:cuan_app/pages/launch/launch_page.dart';
import 'package:cuan_app/pages/launch/login_page.dart';
import 'package:cuan_app/pages/launch/otp_insert_page.dart';
import 'package:cuan_app/pages/launch/register_tambahan.dart';
import 'package:cuan_app/pages/launch/welcome_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/styles/app_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeStorage extends TokenStorage {
  String? access;
  String? refresh;

  @override
  Future<void> saveTokens({
    required String access,
    required String refresh,
  }) async {
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<String?> getAccess() async => access;

  @override
  Future<String?> getRefresh() async => refresh;

  @override
  Future<void> clear() async => access = refresh = null;

  @override
  Future<String?> deviceId() async => 'device-uji-0123456789';
}

typedef _Reply = ({int status, Object? body, Map<String, String>? headers});

_Reply _ok(Object body) => (status: 200, body: body, headers: null);
_Reply _err(int status, String detail, {Map<String, String>? headers}) =>
    (status: status, body: {'detail': detail}, headers: headers);

/// Server tiruan: jawaban per path, mencatat semua request.
class _Server implements HttpClientAdapter {
  final routes = <String, _Reply Function(RequestOptions)>{};
  final calls = <RequestOptions>[];

  List<String> get paths => calls.map((c) => c.path).toList();
  Map<String, dynamic> body(String path) =>
      calls.lastWhere((c) => c.path == path).data as Map<String, dynamic>;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    final h = routes[options.path];
    final r = h == null ? _err(404, 'Not Found') : h(options);
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        for (final e in (r.headers ?? const {}).entries) e.key: [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final _loginOk = _ok({
  'otp_token': 'otp',
  'expires_in': 900,
  'phone': '+6281234567890',
});
final _otpOk = _ok({'challenge_id': 'ch1', 'expires_in': 120});
final _verifyOk = _ok({
  'Access_token': 'a',
  'Refresh_token': 'r',
  'expires_in': 3600,
});
final _meOk = _ok({
  'name': 'Albert',
  'email': 'albert@b.com',
  'role': 'user',
  'is_member': false,
});

class _Env {
  _Env() {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = server;
    service = AuthService.withDio(dio, storage);
    auth = AuthProvider(storage, authService: service);
    server.routes['/users/me'] = (_) => _meOk;
  }

  final server = _Server();
  final storage = _FakeStorage();
  late final AuthService service;
  late final AuthProvider auth;
}

Future<void> _frames(WidgetTester t, int ms) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

void _tall(WidgetTester t, [Size size = const Size(420, 1100)]) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// App dengan route auth sungguhan; Welcome/Main diganti penanda.
Widget _app(_Env env, {required String initial, Object? args}) {
  Route<dynamic> route(RouteSettings s) {
    final page = switch (s.name) {
      AppRoutes.welcome => const Scaffold(body: Text('WELCOME')),
      AppRoutes.launch => const Scaffold(body: Text('LAUNCH')),
      _ => Builder(builder: AppRoutes.pages[s.name]!),
    };
    return MaterialPageRoute(builder: (_) => page, settings: s);
  }

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: env.auth),
      Provider<AuthService>.value(value: env.service),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      onGenerateRoute: route,
      // Hanya halaman awal ini (initialRoute "/x" ikut menumpuk "/" = splash).
      onGenerateInitialRoutes: (_) => [
        route(RouteSettings(name: initial, arguments: args)),
      ],
    ),
  );
}

Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
}

void main() {
  group('Masuk', () {
    testWidgets('berhasil: langsung ke isi kode, kode email dikirim otomatis', (
      t,
    ) async {
      _tall(t);
      final env = _Env();
      env.server.routes['/auth/login'] = (_) => _loginOk;
      env.server.routes['/auth/otp/request'] = (_) => _otpOk;

      await t.pumpWidget(_app(env, initial: AppRoutes.login));
      await _frames(t, 500);
      await t.enterText(find.byType(TextFormField).at(0), 'albert@b.com');
      await t.enterText(find.byType(TextFormField).at(1), 'rahasia123');
      await t.tap(find.text('Masuk').last);
      await _frames(t, 800);

      expect(find.text('Cek email kamu'), findsOneWidget);
      expect(find.text('Pilih Metode Verifikasi'), findsNothing);
      expect(env.server.paths, contains('/auth/otp/request'));
      expect(env.server.body('/auth/otp/request'), {'type': 'email'});
      expect(find.textContaining('al***@b.com'), findsOneWidget);
      expect(find.text('Kode berlaku 02:00'), findsOneWidget);
      expect(find.text('Kirim ulang dalam 0:20'), findsOneWidget);
      expect(find.text('Belum masuk? Cek folder Spam atau Promosi.'), findsOne);

      await t.pump(const Duration(seconds: 20));
      await _frames(t, 300);
      expect(find.textContaining('Kode berlaku 01:'), findsOneWidget);
      expect(find.text('Kirim ulang kode'), findsOneWidget);
      await _end(t);
    });

    testWidgets('password salah: pesan server tampil di halaman', (t) async {
      _tall(t);
      final env = _Env();
      env.server.routes['/auth/login'] = (_) =>
          _err(401, 'Email atau password salah');

      await t.pumpWidget(_app(env, initial: AppRoutes.login));
      await _frames(t, 500);
      await t.enterText(find.byType(TextFormField).at(0), 'albert@b.com');
      await t.enterText(find.byType(TextFormField).at(1), 'salahsalah');
      await t.tap(find.text('Masuk').last);
      await _frames(t, 600);

      expect(find.byType(AuthErrorBanner), findsOneWidget);
      expect(find.text('Email atau password salah'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      // mengetik lagi menghapus pesan
      await t.enterText(find.byType(TextFormField).at(1), 'salahsalah1');
      await _frames(t, 300);
      expect(find.byType(AuthErrorBanner), findsNothing);
      await _end(t);
    });

    testWidgets('email dari Daftar terisi, pesan tampil di atas form', (
      t,
    ) async {
      _tall(t);
      final env = _Env();
      await t.pumpWidget(
        _app(
          env,
          initial: AppRoutes.login,
          args: {'email': 'albert@b.com', 'notice': 'Akun berhasil dibuat.'},
        ),
      );
      await _frames(t, 500);
      expect(find.text('albert@b.com'), findsOneWidget);
      expect(find.text('Akun berhasil dibuat.'), findsOneWidget);
      await _end(t);
    });

    testWidgets('validasi email saat isian ditinggalkan', (t) async {
      _tall(t);
      final env = _Env();
      await t.pumpWidget(_app(env, initial: AppRoutes.login));
      await _frames(t, 500);
      await t.enterText(find.byType(TextFormField).at(0), 'bukan-email');
      expect(find.text('Email tidak valid'), findsNothing);
      await t.tap(find.byType(TextFormField).at(1));
      await _frames(t, 200);
      expect(find.text('Email tidak valid'), findsOneWidget);
      await _end(t);
    });
  });

  group('Kode OTP', () {
    Future<_Env> open(WidgetTester t) async {
      _tall(t);
      final env = _Env();
      await t.pumpWidget(
        _app(
          env,
          initial: AppRoutes.otpInsert,
          args: {'type': OtpVerificationType.email, 'contact': 'al***@b.com'},
        ),
      );
      return env;
    }

    testWidgets('429: pesan backend + hitung mundur dari Retry-After', (
      t,
    ) async {
      _tall(t);
      final env = _Env();
      env.server.routes['/auth/otp/request'] = (_) => _err(
        429,
        'Tunggu 12 detik sebelum meminta kode lagi.',
        headers: {'retry-after': '12'},
      );
      await t.pumpWidget(
        _app(
          env,
          initial: AppRoutes.otpInsert,
          args: {'type': OtpVerificationType.email, 'contact': 'al***@b.com'},
        ),
      );
      await _frames(t, 600);
      expect(
        find.text('Tunggu 12 detik sebelum meminta kode lagi.'),
        findsOneWidget,
      );
      expect(find.text('Kirim ulang dalam 0:12'), findsOneWidget);
      await _end(t);
    });

    testWidgets('kode salah: pesan + goyang, kode benar: ke Welcome', (
      t,
    ) async {
      final env = await open(t);
      var good = false;
      env.server.routes['/auth/otp/request'] = (_) => _otpOk;
      env.server.routes['/auth/otp/verify'] = (_) =>
          good ? _verifyOk : _err(400, 'Kode OTP salah');
      await _frames(t, 600);

      await t.enterText(find.byType(TextField), '111111');
      await _frames(t, 300);
      expect(find.text('Kode OTP salah'), findsOneWidget);

      good = true;
      await t.enterText(find.byType(TextField), '222222');
      await _frames(t, 600);
      expect(env.server.body('/auth/otp/verify'), {
        'challenge_id': 'ch1',
        'code': '222222',
        'device_id': 'device-uji-0123456789',
      });
      expect(find.text('WELCOME'), findsOneWidget);
      expect(env.storage.refresh, 'r');
      await _end(t);
    });

    testWidgets('kode yang ditempel dengan spasi tetap 6 digit', (t) async {
      final env = await open(t);
      env.server.routes['/auth/otp/request'] = (_) => _otpOk;
      env.server.routes['/auth/otp/verify'] = (_) => _verifyOk;
      await _frames(t, 600);

      final field = t.widget<TextField>(find.byType(TextField));
      expect(field.autofocus, isTrue);
      expect(field.autofillHints, contains(AutofillHints.oneTimeCode));
      // Formatter berjalan berurutan: digitsOnly dulu, baru batas 6.
      var v = const TextEditingValue(text: '123 456');
      for (final f in field.inputFormatters!) {
        v = f.formatEditUpdate(TextEditingValue.empty, v);
      }
      expect(v.text, '123456');
      await _end(t);
    });

    testWidgets('kode habis: pesan kedaluwarsa', (t) async {
      final env = await open(t);
      env.server.routes['/auth/otp/request'] = (_) =>
          _ok({'challenge_id': 'ch1', 'expires_in': 3});
      await _frames(t, 600);
      await t.pump(const Duration(seconds: 4));
      await _frames(t, 300);
      expect(
        find.text('Kode sudah kedaluwarsa. Minta kode baru di bawah.'),
        findsOneWidget,
      );
      await _end(t);
    });
  });

  group('Daftar', () {
    Future<_Env> step2(WidgetTester t) async {
      _tall(t, const Size(420, 1400));
      final env = _Env();
      env.auth.saveRegisterStep1(
        name: 'Albert',
        email: 'albert@b.com',
        phoneRaw: '081234567890',
      );
      await t.pumpWidget(_app(env, initial: AppRoutes.registerTambahan));
      await _frames(t, 700);
      return env;
    }

    Future<void> fillPassword(WidgetTester t) async {
      await t.enterText(find.byType(TextFormField).at(0), 'rahasia123');
      await t.enterText(find.byType(TextFormField).at(1), 'rahasia123');
    }

    testWidgets('langkah 2: cukup password, profil opsional', (t) async {
      final env = await step2(t);
      env.server.routes['/auth/register'] = (_) =>
          _ok({'user_id': 'u1', 'email': 'albert@b.com'});
      env.server.routes['/auth/login'] = (_) => _loginOk;
      env.server.routes['/auth/otp/request'] = (_) => _otpOk;

      expect(find.text('Username (opsional)'), findsOneWidget);
      expect(find.text('Tanggal Lahir (opsional)'), findsOneWidget);
      expect(find.textContaining('Langkah 2 dari 2'), findsOneWidget);

      await fillPassword(t);
      await t.tap(find.text('Daftar'));
      await _frames(t, 900);

      final body = env.server.body('/auth/register');
      expect(body['phone'], '+6281234567890');
      expect(body.containsKey('username'), isFalse);
      expect(body.containsKey('birth_date'), isFalse);

      expect(find.text('Cek email kamu'), findsOneWidget);
      expect(
        find.text(
          'Akun berhasil dibuat. Masukkan kode dari email untuk masuk.',
        ),
        findsOneWidget,
      );
      await _end(t);
    });

    testWidgets('password tidak sama ditolak', (t) async {
      final env = await step2(t);
      await t.enterText(find.byType(TextFormField).at(0), 'rahasia123');
      await t.enterText(find.byType(TextFormField).at(1), 'rahasia999');
      await t.tap(find.text('Daftar'));
      await _frames(t, 300);
      expect(find.text('Password tidak sama'), findsOneWidget);
      expect(env.server.paths, isNot(contains('/auth/register')));
      await _end(t);
    });

    testWidgets(
      'akun dibuat tapi masuk otomatis gagal: ke Masuk, email terisi',
      (t) async {
        final env = await step2(t);
        env.server.routes['/auth/register'] = (_) =>
            _ok({'user_id': 'u1', 'email': 'albert@b.com'});
        env.server.routes['/auth/login'] = (_) => _err(403, 'Akun belum aktif');
        await fillPassword(t);
        await t.tap(find.text('Daftar'));
        await _frames(t, 900);

        expect(find.byType(LoginPage), findsOneWidget);
        expect(find.text('albert@b.com'), findsOneWidget);
        expect(
          find.text('Akun berhasil dibuat. Masukkan password untuk masuk.'),
          findsOneWidget,
        );
        expect(find.byType(RegisterTambahan), findsNothing);
        await _end(t);
      },
    );

    testWidgets('gagal daftar: pesan di halaman, tetap di langkah 2', (
      t,
    ) async {
      final env = await step2(t);
      env.server.routes['/auth/register'] = (_) =>
          _err(400, 'Username sudah dipakai');
      await fillPassword(t);
      await t.tap(find.text('Daftar'));
      await _frames(t, 600);
      expect(find.text('Username sudah dipakai'), findsOneWidget);
      expect(find.byType(RegisterTambahan), findsOneWidget);
      await _end(t);
    });

    test('tanggal lahir ditulis lengkap', () {
      expect(formatTanggalLahir(DateTime(1990, 5, 21)), '21 Mei 1990');
      expect(formatTanggalLahir(DateTime(2001, 12, 3)), '3 Desember 2001');
    });

    testWidgets('nomor HP sudah terdaftar: "Ganti Nomor HP" fokus ke nomor', (
      t,
    ) async {
      _tall(t);
      final env = _Env();
      env.server.routes['/auth/check'] = (_) =>
          _ok({'email_exists': false, 'phone_exists': true});
      await t.pumpWidget(_app(env, initial: AppRoutes.register));
      await _frames(t, 600);
      await t.enterText(find.byType(TextFormField).at(0), 'Albert');
      await t.enterText(find.byType(TextFormField).at(1), 'albert@b.com');
      await t.enterText(find.byType(TextFormField).at(2), '081234567890');
      await t.tap(find.text('Lanjutkan'));
      await _frames(t, 800);

      expect(find.text('Akun Sudah Terdaftar'), findsOneWidget);
      expect(find.byTooltip('Tutup'), findsOneWidget);
      await t.tap(find.text('Ganti Nomor HP'));
      await _frames(t, 600);

      final phone = t.widget<TextFormField>(find.byType(TextFormField).at(2));
      final editable = find.descendant(
        of: find.byWidget(phone),
        matching: find.byType(EditableText),
      );
      expect(t.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
      expect(
        find.text('Nomor HP sudah terdaftar. Gunakan nomor lain atau masuk.'),
        findsOneWidget,
      );
      await _end(t);
    });

    testWidgets('isian nomor HP: contoh, bendera lokal, satu label', (t) async {
      _tall(t);
      final env = _Env();
      await t.pumpWidget(_app(env, initial: AppRoutes.register));
      await _frames(t, 600);
      expect(find.text('Nomor HP'), findsOneWidget);
      expect(find.text('Boleh diawali 0, mis. 0812 3456 7890'), findsOneWidget);
      expect(find.byType(Image), findsNothing); // dulu flagcdn.com
      final red = find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == const Color(0xFFE70011),
      );
      expect(t.getSize(red).width, greaterThan(15)); // merah benar-benar tergambar
      expect(find.textContaining('Langkah 1 dari 2'), findsOneWidget);
      await _end(t);
    });
  });

  group('Lupa password', () {
    Future<_Env> open(WidgetTester t, {required bool registered}) async {
      _tall(t);
      final env = _Env();
      env.server.routes['/auth/forgot-password/check'] = (_) =>
          _ok({'eligible': registered});
      env.server.routes['/auth/forgot-password'] = (_) =>
          _ok({'message': 'ok'});
      await t.pumpWidget(
        MultiProvider(
          providers: [Provider<AuthService>.value(value: env.service)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ForgotPasswordPage(initialEmail: 'albert@b.com'),
          ),
        ),
      );
      await _frames(t, 500);
      return env;
    }

    testWidgets('Kirim langsung mengirim link, tanpa pop-up', (t) async {
      final env = await open(t, registered: true);
      await t.tap(find.text('Kirim link'));
      await _frames(t, 600);

      expect(env.server.paths, contains('/auth/forgot-password'));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Link sudah dikirim'), findsOneWidget);
      expect(find.textContaining('al***@b.com'), findsOneWidget);
      expect(find.textContaining('30 menit'), findsOneWidget);
      expect(find.textContaining('Spam'), findsOneWidget);
      expect(find.text('Kirim ulang dalam 1:00'), findsOneWidget);

      await t.pump(const Duration(seconds: 60));
      await _frames(t, 100);
      expect(find.text('Kirim ulang link'), findsOneWidget);
      await t.tap(find.text('Kirim ulang link'));
      await _frames(t, 400);
      expect(
        env.server.paths.where((p) => p == '/auth/forgot-password').length,
        2,
      );
      expect(find.text('Link baru sudah dikirim.'), findsOneWidget);
      await _end(t);
    });

    testWidgets('email tidak terdaftar: pesan di isian, tidak mengirim', (
      t,
    ) async {
      final env = await open(t, registered: false);
      await t.tap(find.text('Kirim link'));
      await _frames(t, 600);
      expect(
        find.text('Email ini belum terdaftar. Periksa lagi ejaannya.'),
        findsOneWidget,
      );
      expect(env.server.paths, isNot(contains('/auth/forgot-password')));
      await _end(t);
    });

    testWidgets('email kosong / tidak valid ditolak sebelum tanya server', (
      t,
    ) async {
      _tall(t);
      final env = _Env();
      await t.pumpWidget(
        Provider<AuthService>.value(
          value: env.service,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ForgotPasswordPage(),
          ),
        ),
      );
      await _frames(t, 500);
      await t.tap(find.text('Kirim link'));
      await _frames(t, 200);
      expect(find.text('Wajib diisi'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), 'bukan-email');
      await t.tap(find.text('Kirim link'));
      await _frames(t, 200);
      expect(find.text('Email tidak valid'), findsOneWidget);
      expect(env.server.calls, isEmpty);
      await _end(t);
    });
  });

  testWidgets('Welcome: nama panjang tidak overflow', (t) async {
    _tall(t, const Size(320, 640));
    final env = _Env();
    await t.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: env.auth,
        child: MaterialApp(
          theme: AppTheme.light,
          routes: {AppRoutes.main: (_) => const SizedBox()},
          home: const WelcomePage(
            displayName: 'Albert Bartholomew Sudarsono Wijayakusuma',
          ),
        ),
      ),
    );
    await _frames(t, 600);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 2));
    await _end(t);
  });

  testWidgets('Launch: HP mendatar tidak overflow, tombol "Masuk"', (t) async {
    _tall(t, const Size(800, 360));
    await t.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const LaunchPage()),
    );
    await _frames(t, 800);
    expect(t.takeException(), isNull);
    expect(find.text('Login'), findsNothing);
    await t.scrollUntilVisible(find.text('Daftar'), 100);
    expect(find.text('Daftar'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });
}
