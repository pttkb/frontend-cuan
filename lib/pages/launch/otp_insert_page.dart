import 'dart:async';

import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/components/auth_banners.dart';
import 'package:cuan_app/components/shake.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/utils/form_styles.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

// Tetap di file ini ya biar gampang dipakai di AppRoutes (alias import)
enum OtpVerificationType { whatsapp, email }

/// Jeda minimal antar permintaan kode di backend (OTP_REQUEST_COOLDOWN_SECONDS).
const kOtpResendCooldown = 20;

/// Halaman isi kode OTP.
///
/// Tanpa `challengeId` (alur biasa setelah Masuk / Daftar) halaman ini
/// langsung meminta kode ke email, jadi user tidak perlu memilih metode
/// dulu. Argumen route: `type`, `contact` (sudah disamarkan), opsional
/// `challengeId`, `expiresIn`, dan `notice` (mis. "Akun berhasil dibuat").
class OtpInsertPage extends StatefulWidget {
  final OtpVerificationType verificationType;
  final String contactInfo;

  final String? challengeId;
  final int? expiresIn; // detik

  const OtpInsertPage({
    super.key,
    required this.verificationType,
    required this.contactInfo,
    this.challengeId,
    this.expiresIn,
  });

  @override
  State<OtpInsertPage> createState() => _OtpInsertPageState();
}

class _OtpInsertPageState extends State<OtpInsertPage> {
  final _otpController = TextEditingController();
  final _otpFocus = FocusNode();

  bool _sending = false; // meminta kode (pertama kali atau kirim ulang)
  bool _submitting = false; // memverifikasi kode
  String? _error;
  String? _notice;
  int _shake = 0;

  Timer? _timer;
  int _codeLeft = 0; // kode masih berlaku berapa detik
  int _resendLeft = 0; // boleh kirim ulang setelah berapa detik
  String? _challengeId;

  bool _hydrated = false;

  bool get _isEmail => widget.verificationType == OtpVerificationType.email;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hydrated) return;
    _hydrated = true;

    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    _notice = args?['notice'] as String?;
    _challengeId = widget.challengeId ?? args?['challengeId'] as String?;
    final exp = widget.expiresIn ?? (args?['expiresIn'] as int?);

    if (_challengeId != null) {
      _startCountdown(code: exp ?? 120, resend: kOtpResendCooldown);
    } else {
      // A7: kode langsung dikirim, tanpa halaman pilih metode.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _send(first: true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _startCountdown({int? code, int? resend}) {
    setState(() {
      if (code != null) _codeLeft = code;
      if (resend != null) _resendLeft = resend;
    });
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_codeLeft <= 0 && _resendLeft <= 0) return;
      setState(() {
        if (_codeLeft > 0) _codeLeft--;
        if (_resendLeft > 0) _resendLeft--;
      });
    });
  }

  Future<void> _send({bool first = false}) async {
    if (_sending || _submitting) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final (id, expiresIn, codeDev) = await context
          .read<AuthProvider>()
          .requestOtp(widget.verificationType);
      if (!mounted) return;
      _challengeId = id;
      _otpController.clear();
      _startCountdown(code: expiresIn, resend: kOtpResendCooldown);
      final messenger = ScaffoldMessenger.of(context);
      if (!first) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Kode baru sudah dikirim.')),
        );
      }
      // Hanya muncul kalau backend jalan dengan DEBUG_OTP (pengembangan).
      if (codeDev != null && codeDev.isNotEmpty) {
        messenger.showSnackBar(SnackBar(content: Text('Kode DEV: $codeDev')));
      }
    } catch (e) {
      if (!mounted) return;
      // 429: backend memberi tahu harus menunggu berapa detik.
      final wait = e is DioException && e.response?.statusCode == 429
          ? int.tryParse(e.response?.headers.value('retry-after') ?? '')
          : null;
      if (wait != null) _startCountdown(resend: wait);
      setState(
        () => _error = friendlyError(
          e,
          fallback: 'Kode belum bisa dikirim. Coba lagi.',
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verifyOtp(String code) async {
    if (_submitting) return;
    if (_challengeId == null) {
      setState(() => _error = 'Kode belum terkirim. Tekan "Kirim ulang kode".');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final auth = context.read<AuthProvider>();
      final ok = await auth.verifyOtp(challengeId: _challengeId!, code: code);
      if (!mounted) return;
      if (ok) {
        if (auth.me == null) await auth.refreshMe(); // nama untuk sapaan
        if (!mounted) return;
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.welcome,
          (route) => false,
        );
        return;
      }
      _fail('Kode salah atau sudah kedaluwarsa.');
    } catch (e) {
      if (!mounted) return;
      // Pesan backend (kode salah/kedaluwarsa, terlalu sering dicoba) atau jaringan.
      _fail(friendlyError(e, fallback: 'Gagal memeriksa kode. Coba lagi.'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _fail(String message) {
    HapticFeedback.mediumImpact();
    setState(() {
      _error = message;
      _shake++;
    });
    // Pilih semua digit supaya kode berikutnya langsung menimpa.
    _otpController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _otpController.text.length,
    );
    _otpFocus.requestFocus();
  }

  void _switchAccount() {
    Navigator.pushReplacementNamed(context, AppRoutes.login);
  }

  static String _mmss(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  static String _mss(int s) =>
      '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final muted = cs.onSurface.withValues(alpha: .7);

    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 40),
      duration: const Duration(milliseconds: 320),
      offset: 10,
      child: child,
    );

    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            enter(
              Text(
                _isEmail ? 'Cek email kamu' : 'Cek WhatsApp kamu',
                style: tt.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 6),
            enter(
              Text.rich(
                TextSpan(
                  style: tt.bodyMedium?.copyWith(color: muted, height: 1.4),
                  children: [
                    const TextSpan(text: 'Kami kirim 6 digit kode ke '),
                    TextSpan(
                      text: widget.contactInfo,
                      style: TextStyle(
                        color: cs.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
            ),
            if (_notice != null) ...[
              const SizedBox(height: 16),
              enter(NoticeBanner(text: _notice!)),
            ],
            const SizedBox(height: 24),
            enter(
              Shake(
                trigger: _shake,
                child: TextField(
                  controller: _otpController,
                  focusNode: _otpFocus,
                  autofocus: true,
                  // readOnly, bukan enabled:false: fokus & keyboard tetap ada
                  // supaya kode berikutnya bisa langsung diketik.
                  readOnly: _submitting,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  // digitsOnly dulu: kode yang ditempel "123 456" tetap utuh 6 digit.
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  style: tt.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 8,
                    color: cs.onSurface,
                  ),
                  decoration:
                      formDecoration(
                        context,
                        label: 'Kode verifikasi',
                        hint: '6 digit',
                      ).copyWith(
                        errorText: _error == null ? null : '',
                        hintStyle: tt.bodyLarge?.copyWith(
                          color: cs.onSurface.withValues(alpha: .45),
                          letterSpacing: 0,
                        ),
                      ),
                  onChanged: (v) {
                    if (_error != null) setState(() => _error = null);
                    if (v.length == 6) _verifyOtp(v);
                  },
                  onSubmitted: (v) {
                    if (v.length == 6) _verifyOtp(v);
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            // Satu baris status: memeriksa / mengirim / galat / masa berlaku kode.
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topLeft,
                children: [...previous, ?current],
              ),
              child: _statusLine(context),
            ),
            const SizedBox(height: 4),
            enter(
              Text(
                _isEmail
                    ? 'Belum masuk? Cek folder Spam atau Promosi.'
                    : 'Belum masuk? Pastikan WhatsApp aktif di nomor ini.',
                style: tt.bodySmall?.copyWith(color: muted),
              ),
            ),
            const SizedBox(height: 8),
            enter(
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 0),
                  ),
                  onPressed: _resendLeft > 0 || _sending || _submitting
                      ? null
                      : () => _send(),
                  child: Text(
                    _resendLeft > 0
                        ? 'Kirim ulang dalam ${_mss(_resendLeft)}'
                        : 'Kirim ulang kode',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            enter(
              AppButton.secondary(
                label: 'Ganti akun',
                height: 48,
                onPressed: _submitting ? null : _switchAccount,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusLine(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final muted = cs.onSurface.withValues(alpha: .75);

    Widget busy(String text) => Row(
      key: ValueKey(text),
      children: [
        const CuanSpinner.inline(),
        const SizedBox(width: 10),
        Text(text, style: tt.bodyMedium?.copyWith(color: muted)),
      ],
    );

    if (_submitting) return busy('Memeriksa kode…');
    if (_sending) {
      return busy(
        _challengeId == null ? 'Mengirim kode…' : 'Mengirim ulang kode…',
      );
    }
    if (_error != null) {
      return Semantics(
        key: ValueKey('e$_error'),
        liveRegion: true,
        child: Text(_error!, style: tt.bodyMedium?.copyWith(color: cs.error)),
      );
    }
    if (_challengeId == null) return const SizedBox(key: ValueKey('none'));
    if (_codeLeft <= 0) {
      return Text(
        'Kode sudah kedaluwarsa. Minta kode baru di bawah.',
        key: const ValueKey('expired'),
        style: tt.bodyMedium?.copyWith(color: cs.error),
      );
    }
    return Text(
      'Kode berlaku ${_mmss(_codeLeft)}',
      key: const ValueKey('left'),
      style: tt.bodyMedium?.copyWith(
        color: muted,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
