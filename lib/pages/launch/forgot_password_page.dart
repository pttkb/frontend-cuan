import 'dart:async';

import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/auth_banners.dart';
import 'package:cuan_app/components/shake.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/services/auth_service.dart';
import 'package:cuan_app/utils/form_styles.dart';
import 'package:cuan_app/utils/mask.dart';
import 'package:cuan_app/utils/validators.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Link atur ulang berlaku berapa menit (PASSWORD_RESET_EXPIRE_MINUTES di backend).
const kResetLinkMinutes = 30;

/// Backend tidak mengirim email reset lagi untuk email yang sama dalam 60 detik.
const kResetResendCooldown = 60;

/// Alur lupa password:
/// Masuk -> "Lupa password?" -> isi email -> Kirim (langsung, tanpa pop-up)
/// -> "Link sudah dikirim" (berlaku 30 menit, cek Spam, kirim ulang) -> Kembali ke Masuk.
/// Password baru dibuat di halaman web dari link di email, bukan di dalam app.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key, this.initialEmail});

  /// Email yang sudah diketik di halaman Masuk, supaya tidak perlu mengetik ulang.
  final String? initialEmail;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final _emailController = TextEditingController(
    text: widget.initialEmail ?? '',
  );

  bool _sending = false;
  String? _emailError; // "Email tidak terdaftar" (dari server)
  String? _error; // galat jaringan / server
  int _shake = 0;

  String? _sentTo; // terisi = layar "Link sudah dikirim"
  int _resendLeft = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _resendLeft = kResetResendCooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _resendLeft--);
      if (_resendLeft <= 0) t.cancel();
    });
  }

  Future<void> _submit() async {
    if (_sending) return;
    setState(() {
      _emailError = null;
      _error = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _send(_emailController.text.trim(), resend: false);
  }

  Future<void> _send(String email, {required bool resend}) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final auth = context.read<AuthService>();
    try {
      if (!resend) {
        // Email tidak terdaftar diberi tahu (akun staf juga dianggap tidak terdaftar).
        final registered = await auth.isEmailRegistered(email);
        if (!mounted) return;
        if (!registered) {
          setState(() {
            _emailError = 'Email ini belum terdaftar. Periksa lagi ejaannya.';
            _shake++;
          });
          return;
        }
      }
      await auth.forgotPassword(email);
      if (!mounted) return;
      setState(() => _sentTo = email);
      _startCooldown();
      if (resend) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Link baru sudah dikirim.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final msg = friendlyError(
        e,
        fallback: 'Link belum bisa dikirim. Coba lagi.',
      );
      if (resend) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      } else {
        setState(() {
          _error = msg;
          _shake++;
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: AnimatedSwitcher(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .04),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        ),
        child: _sentTo == null ? _form(context) : _sent(context, _sentTo!),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;

    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 40),
      duration: const Duration(milliseconds: 320),
      offset: 10,
      child: child,
    );

    return SingleChildScrollView(
      key: const ValueKey('form'),
      padding: EdgeInsets.fromLTRB(
        24,
        4,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          enter(
            Text(
              'Lupa Password',
              style: tt.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 6),
          enter(
            Text(
              'Masukkan email akun kamu. Kami kirim link untuk membuat '
              'password baru.',
              style: tt.bodyMedium?.copyWith(
                color: cs.onSurface.withValues(alpha: .65),
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 24),
          enter(
            Shake(
              trigger: _shake,
              child: Form(
                key: _formKey,
                child: TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.send,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (_) {
                    if (_emailError != null || _error != null) {
                      setState(() => _emailError = _error = null);
                    }
                  },
                  onFieldSubmitted: (_) => _submit(),
                  decoration: formDecoration(
                    context,
                    label: 'Email',
                    hint: 'nama@email.com',
                    prefix: Icon(
                      Icons.email_outlined,
                      color: cs.onSurface.withValues(alpha: .7),
                    ),
                  ).copyWith(errorText: _emailError),
                  validator: (v) =>
                      Validators.required()(v) ?? Validators.email()(v),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _error == null
                ? const SizedBox(width: double.infinity, height: 28)
                : Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 16),
                    child: AuthErrorBanner(text: _error!),
                  ),
          ),
          enter(
            AppButton(
              label: 'Kirim link',
              loadingLabel: 'Mengirim…',
              loading: _sending,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sent(BuildContext context, String email) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final muted = cs.onSurface.withValues(alpha: .7);
    final resend = _resendLeft > 0
        ? 'Kirim ulang dalam ${_resendLeft ~/ 60}:'
              '${(_resendLeft % 60).toString().padLeft(2, '0')}'
        : 'Kirim ulang link';

    Widget bullet(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: tt.bodyMedium?.copyWith(color: muted, height: 1.4),
            ),
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      key: const ValueKey('sent'),
      padding: EdgeInsets.fromLTRB(
        24,
        4,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mark_email_read_outlined,
                size: 32,
                color: cs.primary,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Link sudah dikirim',
            style: tt.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              style: tt.bodyMedium?.copyWith(color: muted, height: 1.4),
              children: [
                const TextSpan(text: 'Kami kirim link atur ulang password ke '),
                TextSpan(
                  text: maskEmail(email),
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(text: '.'),
              ],
            ),
          ),
          const SizedBox(height: 20),
          bullet(
            Icons.schedule,
            'Link berlaku $kResetLinkMinutes menit dan hanya bisa dipakai sekali.',
          ),
          bullet(
            Icons.folder_outlined,
            'Belum masuk? Cek folder Spam atau Promosi.',
          ),
          bullet(
            Icons.lock_reset,
            'Setelah password diganti, masuk lagi di app dengan password baru.',
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: _resendLeft > 0 || _sending
                ? null
                : () => _send(email, resend: true),
            child: Text(_sending ? 'Mengirim…' : resend),
          ),
          const SizedBox(height: 20),
          AppButton(
            label: 'Kembali ke Masuk',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}
