import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Satu-satunya konfirmasi keluar akun (E14), dipakai Pengaturan dan Profil.
///
/// Kalau user setuju: sesi dicabut di server lalu dihapus dari HP, sisa
/// invoice QRIS dikosongkan, lalu kembali ke halaman awal dengan riwayat
/// halaman dibersihkan.
Future<void> confirmLogout(BuildContext context) async {
  // Diambil sebelum menunggu: tetap bisa dipakai walau halaman pemanggil
  // sudah tertutup saat logout selesai.
  final navigator = Navigator.of(context);
  final auth = context.read<AuthProvider>();
  final qris = context.read<QrisProvider>();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (_) => const _LogoutSheet(
      icon: Icons.logout,
      title: 'Keluar dari akun?',
      message:
          'Untuk memakai Cuan lagi, kamu perlu masuk dengan email, '
          'password, dan kode dari email.',
      confirmLabel: 'Keluar',
    ),
  );
  if (ok != true) return;

  await auth.logout();
  qris.reset();
  navigator.pushNamedAndRemoveUntil(AppRoutes.launch, (route) => false);
}

/// Keluar dari semua perangkat, termasuk HP ini (mis. HP lama hilang).
///
/// Lembar tetap terbuka selama permintaan berjalan; kalau gagal, pesannya
/// tampil di lembar dan user tetap masuk, karena perangkat lain belum keluar.
Future<void> confirmLogoutAll(BuildContext context) async {
  final navigator = Navigator.of(context);
  final auth = context.read<AuthProvider>();
  final qris = context.read<QrisProvider>();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (_) => _LogoutSheet(
      icon: Icons.phonelink_erase,
      title: 'Keluar dari semua perangkat?',
      message:
          'Akunmu akan keluar di semua HP yang pernah dipakai masuk, '
          'termasuk HP ini. Pakai ini kalau HP lama hilang atau pernah '
          'dipinjam orang lain.',
      confirmLabel: 'Keluar dari semua',
      busyLabel: 'Mengeluarkan…',
      action: auth.logoutAllDevices,
    ),
  );
  if (ok != true) return;

  qris.reset();
  navigator.pushNamedAndRemoveUntil(AppRoutes.launch, (route) => false);
}

class _LogoutSheet extends StatefulWidget {
  const _LogoutSheet({
    required this.icon,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.busyLabel,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final String confirmLabel;
  final String? busyLabel;

  /// Dijalankan sebelum lembar ditutup; kalau melempar, lembar tetap terbuka
  /// dengan pesan galat.
  final Future<void> Function()? action;

  @override
  State<_LogoutSheet> createState() => _LogoutSheetState();
}

class _LogoutSheetState extends State<_LogoutSheet> {
  bool _closed = false;
  bool _busy = false;
  String? _error;

  /// Tutup sekali saja, walau tombol tersentuh dua kali.
  void _close(bool keluar) {
    if (_closed || _busy) return;
    _closed = true;
    Navigator.pop(context, keluar);
  }

  Future<void> _confirm() async {
    final action = widget.action;
    if (action == null) return _close(true);
    if (_busy || _closed) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(e, fallback: 'Gagal keluar. Coba lagi.');
      });
      return;
    }
    if (!mounted) return;
    _busy = false;
    _close(true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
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
                child: Icon(widget.icon, color: cs.error, size: 28),
              ),
              const SizedBox(height: 16),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: tt.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.message,
                textAlign: TextAlign.center,
                style: tt.bodyMedium?.copyWith(
                  color: cs.onSurface.withValues(alpha: .75),
                  height: 1.45,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: tt.bodyMedium?.copyWith(color: cs.error),
                ),
              ],
              const SizedBox(height: 24),
              AppButton.destructive(
                label: widget.confirmLabel,
                loading: _busy,
                loadingLabel: widget.busyLabel,
                height: 50,
                onPressed: _confirm,
              ),
              const SizedBox(height: 12),
              AppButton.secondary(
                label: 'Batal',
                height: 50,
                onPressed: _busy ? null : () => _close(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
