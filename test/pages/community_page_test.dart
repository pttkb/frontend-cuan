import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/pages/screen/community_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/community_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

MeResponse _me({required bool member}) => MeResponse(
  name: 'Tes',
  email: 'tes@example.test',
  role: 'user',
  isMember: member,
);

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  _FakeAuth(this._current);
  MeResponse? _current;

  @override
  MeResponse? get me => _current;

  set current(MeResponse? v) {
    _current = v;
    notifyListeners();
  }

  @override
  Future<String?> refreshMe() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCommunity extends ChangeNotifier implements CommunityProvider {
  _FakeCommunity({this.result});

  /// Hasil joinTelegram: null = sukses, selain itu pesan galat.
  final String? result;
  int joinCalls = 0;

  @override
  bool joining = false;

  @override
  Future<String?> joinTelegram() async {
    joinCalls++;
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _confirmText =
    'Pastikan aplikasi Telegram sudah terpasang di HP ini. Kamu akan dibawa ke bot Telegram Cuan untuk mencocokkan nomor HP. '
    'Setelah cocok, bot mengirim link grup yang berlaku 5 menit.';

Widget _app(
  _FakeAuth auth, {
  bool reduce = false,
  _FakeCommunity? community,
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AuthProvider>.value(value: auth),
    ChangeNotifierProvider<CommunityProvider>.value(
      value: community ?? _FakeCommunity(),
    ),
  ],
  child: MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
      child: child!,
    ),
    home: const CommunityPage(),
  ),
);

/// Opasitas efektif [f]: hasil kali semua lapisan pudar di atasnya
/// (FadeTransition dan Opacity), termasuk transisi route.
double _opacityOf(WidgetTester t, Finder f) {
  var v = 1.0;
  for (final w in t.widgetList(
    find.ancestor(
      of: f,
      matching: find.byWidgetPredicate(
        (w) => w is FadeTransition || w is Opacity,
      ),
    ),
  )) {
    v *= w is FadeTransition ? w.opacity.value : (w as Opacity).opacity;
  }
  return v;
}

/// Skala ikon centang kartu member saat ini.
double _iconScale(WidgetTester t) => t
    .widget<ScaleTransition>(
      find
          .ancestor(
            of: find.byIcon(Icons.verified_rounded),
            matching: find.byType(ScaleTransition),
          )
          .first,
    )
    .scale
    .value;

void main() {
  testWidgets('dibuka: ilustrasi, teks, lalu tombol muncul bertahap', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(_app(_FakeAuth(_me(member: false))));
    await t.pump(const Duration(milliseconds: 60));

    final join = find.text('Join Sekarang!');
    expect(_opacityOf(t, join), 0); // tombol masih menunggu gilirannya
    final staggers = t.widgetList<StaggerIn>(find.byType(StaggerIn)).toList();
    expect(staggers.map((s) => s.index), [0, 1, 2, 3]);

    await t.pumpAndSettle();
    expect(_opacityOf(t, join), 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('selesai bayar: tombol Join jadi kartu member, centang pop', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final auth = _FakeAuth(_me(member: false));
    await t.pumpWidget(_app(auth));
    await t.pumpAndSettle();

    auth.current = _me(member: true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    // Pudar-silang: keduanya masih ada sesaat.
    expect(find.text('Join Sekarang!'), findsOneWidget);
    expect(find.text('Membership Aktif'), findsOneWidget);
    expect(_iconScale(t), lessThan(1)); // centang sedang "pop"

    await t.pumpAndSettle();
    expect(find.text('Join Sekarang!'), findsNothing);
    expect(_iconScale(t), 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('dibuka oleh member atau profil baru termuat: tanpa pop', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    // Profil belum ada lalu termuat sebagai member: bukan "baru jadi member".
    final auth = _FakeAuth(null);
    await t.pumpWidget(_app(auth));
    await t.pumpAndSettle();
    auth.current = _me(member: true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(_iconScale(t), 1);
    await t.pumpAndSettle();
  });

  testWidgets('member melihat tombol Masuk Grup Telegram, non-member tidak', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(_app(_FakeAuth(_me(member: true))));
    await t.pumpAndSettle();
    expect(find.text('Masuk Grup Telegram'), findsOneWidget);

    await t.pumpWidget(_app(_FakeAuth(_me(member: false))));
    await t.pumpAndSettle();
    expect(find.text('Masuk Grup Telegram'), findsNothing);
    expect(find.text('Join Sekarang!'), findsOneWidget);
  });

  testWidgets('tap: lembar konfirmasi, Lanjutkan memanggil joinTelegram sekali', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final community = _FakeCommunity();
    await t.pumpWidget(
      _app(_FakeAuth(_me(member: true)), community: community),
    );
    await t.pumpAndSettle();

    await t.tap(find.text('Masuk Grup Telegram'));
    await t.pumpAndSettle();
    expect(find.text(_confirmText), findsOneWidget);
    expect(community.joinCalls, 0);

    await t.tap(find.text('Lanjutkan'));
    await t.pumpAndSettle();
    expect(community.joinCalls, 1);
    expect(find.text(_confirmText), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('galat dari joinTelegram tampil di SnackBar', (t) async {
    await t.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    const msg = 'Isi nomor HP di Profil dulu, lalu coba lagi.';
    await t.pumpWidget(
      _app(
        _FakeAuth(_me(member: true)),
        community: _FakeCommunity(result: msg),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.text('Masuk Grup Telegram'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lanjutkan'));
    await t.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.text(msg)),
      findsOneWidget,
    );
  });

  testWidgets('animasi HP dimatikan: langsung tampil dan langsung berganti', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final auth = _FakeAuth(_me(member: false));
    await t.pumpWidget(_app(auth, reduce: true));
    await t.pump();
    expect(_opacityOf(t, find.text('Join Sekarang!')), 1);

    auth.current = _me(member: true);
    await t.pump();
    await t.pump();
    expect(find.text('Join Sekarang!'), findsNothing);
    expect(_iconScale(t), 1);
  });
}
