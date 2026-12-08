import 'dart:async';

import 'package:cuan_app/components/default_avatar.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class WelcomePage extends StatefulWidget {
  final String displayName;
  final String? avatarUrl;
  const WelcomePage({super.key, required this.displayName, this.avatarUrl});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  Timer? _t;

  // brand gradient: turquoise → teal (sesuai yang kita pakai di Launch/Login)
  static const _brand = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF00A3A8), Color(0xFF006E72)],
  );

  @override
  void initState() {
    super.initState();
    // tampil 1.8 detik lalu ke MainPage
    _t = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, AppRoutes.main);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final auth = context.watch<AuthProvider>();
    final name = auth.displayName;
    // final avatarUrl = auth.avatarUrl;

    return PopScope(
      canPop: false, // blok back: user tidak bisa kembali ke OTP
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return; // sudah pop, tidak perlu apa-apa
        // Belum pop karena kita blok. Di sini kamu bisa kasih feedback, logging, dll.
        // ScaffoldMessenger.of(context).showSnackBar(...);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // belum ada fitur ubah foto: avatarUrl null -> foto profil bawaan
                StaggerIn(
                  index: 0,
                  duration: const Duration(milliseconds: 420),
                  child: widget.avatarUrl != null
                      ? CircleAvatar(
                          radius: 44,
                          backgroundColor: cs.surfaceContainerHighest,
                          backgroundImage: NetworkImage(widget.avatarUrl!),
                        )
                      : const DefaultAvatar(radius: 44),
                ),
                const SizedBox(height: 24),
                // A19: nama panjang turun ke baris kedua, tidak terpotong / overflow.
                StaggerIn(
                  index: 1,
                  step: const Duration(milliseconds: 120),
                  duration: const Duration(milliseconds: 420),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final style = tt.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        );
                        return Text.rich(
                          TextSpan(
                            style: style,
                            children: [
                              const TextSpan(text: 'Halo, '),
                              TextSpan(
                                text: name.isEmpty ? 'User' : name,
                                style: TextStyle(
                                  foreground: Paint()
                                    ..shader = _brand.createShader(
                                      Rect.fromLTWH(0, 0, box.maxWidth, 40),
                                    ),
                                ),
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
