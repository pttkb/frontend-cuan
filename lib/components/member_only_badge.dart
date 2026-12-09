import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Video khusus member: badge hanya untuk yang belum bisa membukanya.
/// Profil belum termuat → `false` (tidak berkedip untuk member); superadmin
/// membuka semua video tanpa langganan (backend `has_full_content_access`).
bool needsMemberBadge(MeResponse? me) =>
    me != null && !me.isMember && me.role != 'superadmin';

/// Gembok + "Khusus member" di atas cover Modul.
class MemberOnlyBadge extends StatelessWidget {
  const MemberOnlyBadge({super.key, this.margin = EdgeInsets.zero});

  /// Jarak di sekitar badge, hanya dipakai saat badge tampil.
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final me = context.select<AuthProvider, MeResponse?>((a) => a.me);
    if (!needsMemberBadge(me)) return const SizedBox.shrink();
    return Padding(padding: margin, child: _pill);
  }

  static final Widget _pill = DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, size: 12, color: Colors.white),
          SizedBox(width: 4),
          Text(
            'Khusus member',
            style: TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
    ),
  );
}
