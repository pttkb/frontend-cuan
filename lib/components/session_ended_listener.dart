import 'dart:async';

import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/core/session_events.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Navigator utama app, dipakai untuk pindah halaman dari luar halaman
/// (mis. saat server mencabut sesi).
final appNavigatorKey = GlobalKey<NavigatorState>();

/// Saat server mencabut sesi HP ini (mis. akun masuk di perangkat ke-4),
/// kosongkan data user, buka halaman Masuk, lalu tampilkan alasannya.
///
/// Dipasang di `MaterialApp.builder`. Beberapa request yang gagal bersamaan
/// hanya memunculkan satu pesan.
class SessionEndedListener extends StatefulWidget {
  const SessionEndedListener({super.key, required this.child});

  final Widget child;

  @override
  State<SessionEndedListener> createState() => _SessionEndedListenerState();
}

class _SessionEndedListenerState extends State<SessionEndedListener> {
  StreamSubscription<SessionEnded>? _sub;
  bool _handling = false;

  @override
  void initState() {
    super.initState();
    _sub = SessionEvents.stream.listen(_onEnded);
  }

  Future<void> _onEnded(SessionEnded event) async {
    final nav = appNavigatorKey.currentState;
    if (_handling || nav == null || !mounted) return;
    _handling = true;
    try {
      context.read<AuthProvider>().sessionEnded();
      context.read<QrisProvider>().reset();
      nav.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
      await WidgetsBinding.instance.endOfFrame;
      final ctx = appNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      await showDialog<void>(
        context: ctx,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.devices_other),
          title: Text(event.title, textAlign: TextAlign.center),
          content: Text(event.message, textAlign: TextAlign.center),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
    } finally {
      _handling = false;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
