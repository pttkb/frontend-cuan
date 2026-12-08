import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/auth_switch_link.dart';
import 'package:cuan_app/components/auth_banners.dart';
import 'package:cuan_app/components/shake.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/pages/launch/forgot_password_page.dart';
import 'package:cuan_app/pages/launch/otp_insert_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/utils/form_styles.dart';
import 'package:cuan_app/utils/mask.dart';
import 'package:cuan_app/utils/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// Halaman Masuk. Argumen route (opsional): `email` untuk mengisi email
/// (dari Daftar), `notice` untuk pesan di atas form.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _isPasswordVisible = false;
  bool _submitting = false;
  String? _error; // galat dari server, tampil di atas tombol
  String? _notice;
  int _shake = 0;
  bool _hydrated = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hydrated) return;
    _hydrated = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final email = args['email'];
      if (email is String && email.isNotEmpty) {
        _emailController.text = email;
        // email sudah terisi: langsung ke password
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _passwordFocus.requestFocus();
        });
      }
      _notice = args['notice'] as String?;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  // Lupa password -> halaman isi email (email yang sudah diketik di sini ikut terbawa)
  void _forgotPassword() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ForgotPasswordPage(initialEmail: _emailController.text.trim()),
      ),
    );
  }

  Future<void> _submit() async {
    if (_submitting) return; // cegah terkirim dua kali
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final email = _emailController.text.trim();
    final auth = context.read<AuthProvider>();
    setState(() => _submitting = true);
    final err = await auth.login(email, _passwordController.text);
    if (!mounted) return;
    setState(() => _submitting = false);

    if (err == null) {
      // A7: kode OTP langsung dikirim ke email di halaman berikutnya.
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.otpInsert,
        arguments: {
          'type': OtpVerificationType.email,
          'contact': maskEmail(email),
        },
      );
    } else {
      HapticFeedback.mediumImpact();
      setState(() {
        _error = err;
        _shake++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final iconColor = cs.onSurface.withValues(alpha: .7);

    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 40),
      duration: const Duration(milliseconds: 320),
      offset: 10,
      child: child,
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        // Back hanya kalau ada halaman sebelumnya; kalau Masuk jadi halaman
        // pertama (mis. sesi habis), pop akan menyisakan layar hitam.
        automaticallyImplyLeading: Navigator.canPop(context),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            enter(
              Text(
                'Masuk',
                style: tt.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 6),
            enter(
              Text(
                'Masuk dengan email dan password akun Cuan kamu.',
                style: tt.bodyMedium?.copyWith(
                  color: cs.onSurface.withValues(alpha: .65),
                ),
              ),
            ),
            if (_notice != null) ...[
              const SizedBox(height: 16),
              enter(NoticeBanner(text: _notice!)),
            ],
            const SizedBox(height: 28),

            Form(
              key: _formKey,
              child: AutofillGroup(
                child: Column(
                  children: [
                    enter(
                      TextFormField(
                        controller: _emailController,
                        focusNode: _emailFocus,
                        autovalidateMode: AutovalidateMode.onUnfocus,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        enableSuggestions: false,
                        autocorrect: false,
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                        onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                        decoration: formDecoration(
                          context,
                          label: 'Email',
                          hint: 'nama@email.com',
                          prefix: Icon(Icons.email_outlined, color: iconColor),
                        ),
                        validator: (v) =>
                            Validators.required()(v) ?? Validators.email()(v),
                      ),
                    ),
                    const SizedBox(height: 16),
                    enter(
                      TextFormField(
                        controller: _passwordController,
                        focusNode: _passwordFocus,
                        autovalidateMode: AutovalidateMode.onUnfocus,
                        autofillHints: const [AutofillHints.password],
                        obscureText: !_isPasswordVisible,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                        onFieldSubmitted: (_) => _submit(),
                        decoration: formDecoration(
                          context,
                          label: 'Password',
                          hint: 'Password kamu',
                          prefix: Icon(Icons.lock_outline, color: iconColor),
                          suffix: PasswordVisibilityToggle(
                            visible: _isPasswordVisible,
                            onPressed: () => setState(
                              () => _isPasswordVisible = !_isPasswordVisible,
                            ),
                          ),
                        ),
                        validator: (v) =>
                            Validators.required()(v) ??
                            Validators.minLength(8, 'Password')(v),
                      ),
                    ),
                    enter(
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _forgotPassword,
                          child: const Text('Lupa password?'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Galat dari server (password salah, akun dikunci, offline).
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: _error == null
                  ? const SizedBox(width: double.infinity, height: 20)
                  : Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 16),
                      child: Shake(
                        trigger: _shake,
                        child: AuthErrorBanner(text: _error!),
                      ),
                    ),
            ),
            const SizedBox(height: 12),

            enter(
              AppButton(
                label: 'Masuk',
                loadingLabel: 'Memeriksa…',
                loading: _submitting,
                fontSize: 18,
                onPressed: _submit,
              ),
            ),
            const SizedBox(height: 12),
            enter(
              const AuthSwitchLink(
                question: 'Belum punya akun?',
                action: 'Daftar',
                routeName: AppRoutes.register,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
