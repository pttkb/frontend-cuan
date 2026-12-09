import 'package:cuan_app/components/member_only_badge.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

MeResponse _me({String role = 'user', bool member = false}) => MeResponse(
  name: 'Uji',
  email: 'uji@cuan.test',
  role: role,
  isMember: member,
);

/// Profil diatur langsung oleh tes.
class _Auth extends AuthProvider {
  _Auth() : super(TokenStorage());
  MeResponse? _value;
  @override
  MeResponse? get me => _value;
  set value(MeResponse? v) {
    _value = v;
    notifyListeners();
  }
}

void main() {
  test('needsMemberBadge: hanya user biasa yang belum member', () {
    expect(needsMemberBadge(null), isFalse); // profil belum termuat
    expect(needsMemberBadge(_me(member: true)), isFalse);
    expect(needsMemberBadge(_me(role: 'superadmin')), isFalse);
    expect(needsMemberBadge(_me()), isTrue);
    expect(
      needsMemberBadge(_me(role: 'cs')),
      isTrue,
    ); // staf lain tidak membuka video
  });

  Future<_Auth> pump(WidgetTester t, MeResponse? me) async {
    final auth = _Auth()..value = me;
    await t.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: const MaterialApp(
          home: Scaffold(body: Center(child: MemberOnlyBadge())),
        ),
      ),
    );
    return auth;
  }

  testWidgets('user biasa melihat "Khusus member"', (t) async {
    await pump(t, _me());
    expect(find.text('Khusus member'), findsOneWidget);
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
  });

  testWidgets('member yang profilnya termuat belakangan: tidak pernah tampil', (
    t,
  ) async {
    final auth = await pump(t, null);
    expect(find.text('Khusus member'), findsNothing);
    auth.value = _me(member: true);
    await t.pump();
    expect(find.text('Khusus member'), findsNothing);
  });

  testWidgets('superadmin tidak melihat badge', (t) async {
    await pump(t, _me(role: 'superadmin'));
    expect(find.text('Khusus member'), findsNothing);
  });
}
