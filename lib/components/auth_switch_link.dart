import 'package:flutter/material.dart';

/// Baris "Belum punya akun? Daftar" / "Sudah punya akun? Masuk" di bawah form auth.
/// Pindah halaman memakai replace supaya Login dan Daftar tidak saling menumpuk.
class AuthSwitchLink extends StatelessWidget {
  final String question;
  final String action;
  final String routeName;

  const AuthSwitchLink({
    super.key,
    required this.question,
    required this.action,
    required this.routeName,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          question,
          style: TextStyle(color: cs.onSurface.withValues(alpha: .75)),
        ),
        TextButton(
          onPressed: () => Navigator.pushReplacementNamed(context, routeName),
          child: Text(action, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
