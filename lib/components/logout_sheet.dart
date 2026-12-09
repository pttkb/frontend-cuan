import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Satu-satunya konfirmasi keluar akun (E14), dipakai Pengaturan dan Profil.
///
/// Kalau user setuju: sesi dihapus, sisa invoice QRIS dikosongkan, lalu
/// kembali ke halaman awal dengan riwayat halaman dibersihkan.
Future<void> confirmLogout(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (_) => const _LogoutSheet(),
  );
  if (ok != true || !context.mounted) return;

  await context.read<AuthProvider>().logout();
  if (!context.mounted) return;
  context.read<QrisProvider>().reset();
  Navigator.of(
    context,
  ).pushNamedAndRemoveUntil(AppRoutes.launch, (route) => false);
}

class _LogoutSheet extends StatelessWidget {
  const _LogoutSheet();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: cs.error.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.logout, color: cs.error, size: 28),
            ),
            const SizedBox(height: 16),
            Text(
              'Keluar dari akun?',
              style: tt.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Untuk memakai Cuan lagi, kamu perlu masuk dengan email, '
              'password, dan kode dari email.',
              textAlign: TextAlign.center,
              style: tt.bodyMedium?.copyWith(
                color: cs.onSurface.withValues(alpha: .75),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 24),
            AppButton.destructive(
              label: 'Keluar',
              height: 50,
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 12),
            AppButton.secondary(
              label: 'Batal',
              height: 50,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
  }
}
