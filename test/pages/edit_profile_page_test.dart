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
  String? phoneLockedUntil,
  int days = 10,
  String phone = '+6281234567890',
}) => MeResponse(
  name: 'Tes',
  email: 'tes@example.test',
  phone: phone,
  role: 'user',
  isMember: true,
  profileChangeAvailableOn: lockedUntil,
  profileChangeCooldownDays: days,
  phoneChangeAvailableOn: phoneLockedUntil ?? lockedUntil,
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

/// Tombol di dalam kotak konfirmasi.
Future<void> _answer(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

const _question = 'Apakah kamu yakin akan mengubah profil kamu?';
const _notice =
    'Profil hanya bisa diubah sekali tiap 10 hari. '
    'Periksa semua data dulu sebelum menyimpan.';
const _locked =
    'Profil bisa diubah lagi mulai 8 Januari 2027. '
    'Kalau ada yang perlu segera diperbaiki, hubungi admin.';

void main() {
  group('konfirmasi sebelum simpan', () {
    testWidgets('Periksa lagi tidak menyimpan, Simpan baru menyimpan', (
      tester,
    ) async {
      final auth = _FakeAuth(_me());
      await _open(tester, auth);
      await tester.enterText(find.byType(TextField).first, 'Tes Baru');
      await _save(tester);
      expect(find.text(_question), findsOneWidget);
      // Keterangan lama kunci lebih kecil dan lebih pudar dari pertanyaannya.
      final ask = tester.renderObject<RenderParagraph>(find.text(_question));
      final note = tester.renderObject<RenderParagraph>(
        find.text(
          '(Kamu tidak akan bisa mengganti profil sampai 10 hari ke depan)',
        ),
      );
      expect(note.text.style!.fontSize, lessThan(ask.text.style!.fontSize!));
      expect(note.text.style!.color!.a, lessThan(ask.text.style!.color!.a));
      await _answer(tester, 'Periksa lagi');
      expect(auth.saved, isEmpty);
      expect(find.byType(EditProfilePage), findsOneWidget);
      expect(find.text('Tes Baru'), findsOneWidget);

      await _save(tester);
      await _answer(tester, 'Simpan');
      expect(auth.saved.single.name, 'Tes Baru');
      expect(find.byType(EditProfilePage), findsNothing);
    });

    testWidgets('kunci dimatikan (0 hari): tetap konfirmasi, tanpa kata hari', (
      tester,
    ) async {
      final auth = _FakeAuth(_me(days: 0));
      await _open(tester, auth);
      expect(find.textContaining('hanya bisa diubah'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'Tes Baru');
      await _save(tester);
      expect(find.text(_question), findsOneWidget);
      expect(find.textContaining('tidak akan bisa'), findsNothing);
      await _answer(tester, 'Simpan');
      expect(auth.saved.length, 1);
    });

    testWidgets('isian salah: ditolak dulu, tanpa konfirmasi', (tester) async {
      final auth = _FakeAuth(_me());
      await _open(tester, auth);
      await tester.enterText(_phoneField, '12345');
      await _save(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(auth.saved, isEmpty);
    });
  });

  group('kunci profil', () {
    testWidgets('belum terkunci: aturan 10 hari tampil sebelum mengisi', (
      tester,
    ) async {
      await _open(tester, _FakeAuth(_me()));
      expect(find.text(_notice), findsOneWidget);
    });

    testWidgets('terkunci: semua isian dan tombol mati, ada tanggalnya', (
      tester,
    ) async {
      await _open(tester, _FakeAuth(_me(lockedUntil: '2027-01-08')));
      expect(find.text(_locked), findsOneWidget);
      expect(find.text(_notice), findsNothing);
      expect(find.textContaining('Kalau nomor kamu hilang'), findsNothing);
      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(fields.length, 6);
      expect(fields.every((f) => f.readOnly), isTrue);
      await tester.tap(find.widgetWithText(TextFormField, 'Tanggal Lahir'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.text('Profil terkunci'), findsOneWidget);
      expect(find.text('Simpan'), findsNothing);
    });

    testWidgets('tulisan kunci tidak terpotong di layar HP', (tester) async {
      // Font tes (Ahem) lebih lebar dari font asli, jadi 600 di tes ≈ layar HP sungguhan.
      await _open(
        tester,
        _FakeAuth(_me(lockedUntil: '2027-01-08')),
        width: 600,
      );
      final p = tester.renderObject<RenderParagraph>(find.text(_locked));
      expect(p.didExceedMaxLines, isFalse);
    });

    testWidgets('409 dari server tampil di halaman, isian tidak hilang', (
      tester,
    ) async {
      const pesan =
          'Profil hanya bisa diubah sekali tiap 10 hari. '
          'Kamu bisa mengubahnya lagi mulai 8 Jan 2027.';
      await _open(tester, _FakeAuth(_me(), result: pesan));
      await tester.enterText(_phoneField, '081234567891');
      await _save(tester);
      await _answer(tester, 'Simpan');
      expect(find.text(pesan), findsOneWidget);
      expect(find.text('081234567891'), findsOneWidget);
    });
  });

  // Nomor yang tercatat saat daftar akun atau diganti admin: hanya nomornya yang terkunci.
  group('hanya nomor HP terkunci', () {
    testWidgets('kolom nomor mati, isian lain tetap bisa', (tester) async {
      final auth = _FakeAuth(_me(phoneLockedUntil: '2027-01-08'));
      await _open(tester, auth);
      expect(
        find.text(
          'Bisa diganti lagi mulai 8 Januari 2027. '
          'Kalau nomor kamu hilang, hubungi admin.',
        ),
        findsOneWidget,
      );
      final phone = tester.widget<TextField>(
        find.descendant(of: _phoneField, matching: find.byType(TextField)),
      );
      expect(phone.readOnly, isTrue);
      await tester.enterText(find.byType(TextField).first, 'Tes Baru');
      await _save(tester);
      await _answer(tester, 'Simpan');
      expect(auth.saved.single.name, 'Tes Baru');
      expect(auth.saved.single.phone, isNull);
    });

    testWidgets('nomor salah format dari admin tidak menghalangi isian lain', (
      tester,
    ) async {
      final auth = _FakeAuth(
        _me(phoneLockedUntil: '2027-01-08', phone: '+6208123456789'),
      );
      await _open(tester, auth);
      await tester.enterText(find.byType(TextField).first, 'Tes Baru');
      await _save(tester);
      await _answer(tester, 'Simpan');
      expect(auth.saved.length, 1);
      expect(auth.saved.single.phone, isNull);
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
