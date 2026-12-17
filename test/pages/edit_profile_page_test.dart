import 'package:cuan_app/data/request/update_me_request.dart';
import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/pages/menu/edit_profile_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  _FakeAuth(this._me, {this.result});
  final MeResponse _me;

  /// Hasil updateProfile: null = sukses, selain itu pesan galat.
  final String? result;
  final List<UpdateMeRequest> saved = [];

  @override
  MeResponse? get me => _me;

  @override
  Future<String?> updateProfile(UpdateMeRequest req) async {
    saved.add(req);
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MeResponse _me({
  String? lockedUntil,
  int days = 14,
  String phone = '+6281234567890',
}) => MeResponse(
  name: 'Tes',
  email: 'tes@example.test',
  phone: phone,
  role: 'user',
  isMember: true,
  phoneChangeAvailableOn: lockedUntil,
  phoneChangeCooldownDays: days,
);

Future<void> _open(
  WidgetTester tester,
  _FakeAuth auth, {
  double width = 800,
}) async {
  final originalOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.library == 'image resource service') return;
    originalOnError?.call(details);
  };
  addTearDown(() => FlutterError.onError = originalOnError);
  // Layar tinggi supaya tombol Simpan ikut dibangun tanpa perlu menggulir.
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const EditProfilePage()),
            ),
            child: const Text('buka'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
}

Finder get _phoneField => find.widgetWithText(TextFormField, 'Nomor HP');

Future<void> _save(WidgetTester tester) async {
  await tester.pump(); // label tombol baru jadi "Simpan" setelah ketikan diproses
  await tester.ensureVisible(find.text('Simpan').last);
  await tester.tap(find.text('Simpan').last);
  await tester.pumpAndSettle();
}

void main() {
  group('cooldown nomor HP', () {
    testWidgets('keterangan lama cooldown tampil', (tester) async {
      await _open(tester, _FakeAuth(_me()));
      expect(
        find.text('Nomor HP hanya bisa diganti sekali tiap 14 hari.'),
        findsOneWidget,
      );
    });

    testWidgets('cooldown 0: tanpa keterangan', (tester) async {
      await _open(tester, _FakeAuth(_me(days: 0)));
      expect(find.textContaining('hanya bisa diganti'), findsNothing);
    });

    testWidgets('terkunci: kolom tidak bisa diketik dan ada tanggalnya', (
      tester,
    ) async {
      await _open(tester, _FakeAuth(_me(lockedUntil: '2026-12-31')));
      expect(
        find.text(
          'Bisa diganti lagi mulai 31 Desember 2026. '
          'Kalau nomor kamu hilang, hubungi admin.',
        ),
        findsOneWidget,
      );
      final field = tester.widget<TextField>(
        find.descendant(of: _phoneField, matching: find.byType(TextField)),
      );
      expect(field.readOnly, isTrue);
    });

    testWidgets('ganti nomor: konfirmasi dulu, Periksa lagi tidak menyimpan', (
      tester,
    ) async {
      final auth = _FakeAuth(_me());
      await _open(tester, auth);
      await tester.enterText(_phoneField, '081234567891');
      await _save(tester);
      expect(find.text('Ganti nomor HP?'), findsOneWidget);
      expect(
        find.text(
          'Setelah disimpan, nomor HP tidak bisa diganti lagi selama 14 hari.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Periksa lagi'));
      await tester.pumpAndSettle();
      expect(auth.saved, isEmpty);

      await _save(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Simpan'),
        ),
      );
      await tester.pumpAndSettle();
      expect(auth.saved.length, 1);
      expect(auth.saved.single.phone, '+6281234567891');
    });

    testWidgets('nomor tidak diganti: tanpa konfirmasi', (tester) async {
      final auth = _FakeAuth(_me());
      await _open(tester, auth);
      await tester.enterText(find.byType(TextField).first, 'Tes Baru');
      await _save(tester);
      expect(find.text('Ganti nomor HP?'), findsNothing);
      expect(auth.saved.length, 1);
    });

    testWidgets('terkunci dengan nomor tidak valid: field lain tetap bisa disimpan', (
      tester,
    ) async {
      // Nomor salah format dari admin tidak boleh membuat seluruh profil macet 14 hari.
      final auth = _FakeAuth(
        _me(lockedUntil: '2026-12-31', phone: '+6208123456789'),
      );
      await _open(tester, auth);
      await tester.enterText(find.byType(TextField).first, 'Tes Baru');
      await _save(tester);
      expect(auth.saved.length, 1);
      expect(auth.saved.single.phone, isNull);
    });

    testWidgets('keterangan kunci tidak terpotong di layar HP', (tester) async {
      // Font tes (Ahem) lebih lebar dari font asli, jadi 600 di tes ≈ layar HP sungguhan.
      await _open(tester, _FakeAuth(_me(lockedUntil: '2026-12-31')), width: 600);
      final p = tester.renderObject<RenderParagraph>(
        find.textContaining('Kalau nomor kamu hilang, hubungi admin.'),
      );
      expect(p.didExceedMaxLines, isFalse);
    });

    testWidgets('409 dari server tampil di halaman', (tester) async {
      final auth = _FakeAuth(
        _me(),
        result: 'Nomor HP bisa diganti lagi mulai 31 Des 2026.',
      );
      await _open(tester, auth);
      await tester.enterText(_phoneField, '081234567891');
      await _save(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Simpan'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Nomor HP bisa diganti lagi mulai 31 Des 2026.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('ketikan user tidak ketimpa data lama saat keyboard muncul', (
    tester,
  ) async {
    // Avatar pakai NetworkImage; di test semua HTTP sengaja gagal (400). Abaikan error gambar saja.
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.library == 'image resource service') return;
      originalOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = originalOnError);

    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (_) => MaterialPageRoute(
          settings: const RouteSettings(
            arguments: {'name': 'Albert', 'phone': '+62812345678910'},
          ),
          builder: (_) => const EditProfilePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final nameField = find.byType(TextField).first;
    expect(find.text('Albert'), findsOneWidget);

    await tester.enterText(nameField, 'Alberta');
    // keyboard muncul -> MediaQuery berubah -> dulu didChangeDependencies isi ulang 'Albert'
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(find.text('Alberta'), findsOneWidget);
    expect(find.text('Albert'), findsNothing);
  });
}
