import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/components/auth_switch_link.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/utils/form_styles.dart';
import 'package:cuan_app/utils/validators.dart';
import 'package:provider/provider.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  // Controllers
  final _namaController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();

  // Focus & field keys (untuk validasi saat blur)
  final _namaFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _phoneFocus = FocusNode();

  final _namaFieldKey = GlobalKey<FormFieldState<String>>();
  final _emailFieldKey = GlobalKey<FormFieldState<String>>();
  final _phoneFieldKey = GlobalKey<FormFieldState<String>>();

  // Form key
  final _formKey = GlobalKey<FormState>();
  bool _checking = false;
  bool _emailTaken = false;
  bool _phoneTaken = false;

  @override
  void dispose() {
    _namaController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _namaFocus.dispose();
    _emailFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  void _clearTakenFlags({bool email = false, bool phone = false}) {
    setState(() {
      if (email) _emailTaken = false;
      if (phone) _phoneTaken = false;
    });
  }

  // === Gradients (konsisten) ===

  // helper compose validator
  String? Function(String?) _v(List<String? Function(String?)> vs) {
    return (v) {
      for (final fn in vs) {
        final res = fn(v);
        if (res != null) return res;
      }
      return null;
    };
  }

  void _continue() async {
    if (_checking) return; // cegah cek dua kali
    // validasi semua field saat tombol ditekan
    final ok = _formKey.currentState?.validate() ?? false;
    if (!ok) return;

    // setState(() => _checking = true);
    setState(() {
      _checking = true;
      // reset flag tiap cek baru
      _emailTaken = false;
      _phoneTaken = false;
    });
    final auth = context.read<AuthProvider>();

    try {
      final existence = await auth.checkAccountExistence(
        email: _emailController.text,
        phoneRaw: _phoneController.text,
      );
      if (!mounted) return;
      setState(() => _checking = false);

      if (existence != AccountExistence.none) {
        // TANDAI FIELD MANA YANG SUDAH TERDAFTAR → munculkan error inline
        setState(() {
          _emailTaken =
              existence == AccountExistence.email ||
              existence == AccountExistence.both;
          _phoneTaken =
              existence == AccountExistence.phone ||
              existence == AccountExistence.both;
        });
        // Re-validate untuk memunculkan pesan error
        _emailFieldKey.currentState?.validate();
        _phoneFieldKey.currentState?.validate();

        // Tampilkan bottom sheet yang memaksa user login atau ganti input
        _showExistBlockBottomSheet(context, existence: existence);
        return; // ⛔️ JANGAN LANJUT
      }

      // Kalau belum terdaftar → tetap minta persetujuan -> lanjut tambahan
      _showAgreementBottomSheet(
        context,
        onAgree: () {
          auth.saveRegisterStep1(
            name: _namaController.text,
            email: _emailController.text,
            phoneRaw: _phoneController.text,
          );
          Navigator.pushNamed(context, AppRoutes.registerTambahan);
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _checking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyError(e, fallback: 'Gagal memeriksa akun. Coba lagi.'),
          ),
        ),
      );
    }
  }

  void _showAgreementBottomSheet(
    BuildContext context, {
    required VoidCallback onAgree,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final linkColor = theme.brightness == Brightness.dark
        ? const Color(0xFF00C4CC)
        : cs.primary;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) {
        return Wrap(
          children: [
            Container(
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 60, 24, 30),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.info_outline, color: linkColor, size: 48),
                        const SizedBox(height: 16),
                        RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            style: tt.bodyMedium?.copyWith(
                              color: cs.onSurface.withValues(alpha: 0.8),
                              height: 1.5,
                            ),
                            children: [
                              const TextSpan(
                                text: 'Dengan melanjutkan, kamu menyetujui ',
                              ),
                              TextSpan(
                                text: 'Ketentuan Layanan',
                                style: TextStyle(
                                  color: linkColor,
                                  decoration: TextDecoration.underline,
                                  decorationColor: linkColor,
                                ),
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () {
                                    Navigator.pushNamed(
                                      context,
                                      AppRoutes.terms,
                                    );
                                  },
                              ),
                              const TextSpan(text: ' dan '),
                              TextSpan(
                                text: 'Kebijakan Privasi',
                                style: TextStyle(
                                  color: linkColor,
                                  decoration: TextDecoration.underline,
                                  decorationColor: linkColor,
                                ),
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () {
                                    // Dokumen /legal/terms sudah memuat Kebijakan Privasi juga
                                    Navigator.pushNamed(
                                      context,
                                      AppRoutes.terms,
                                    );
                                  },
                              ),
                              const TextSpan(text: ' dari Cuan.'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        AppButton(
                          label: "Setuju dan lanjutkan",
                          height: 50,
                          onPressed: () {
                            Navigator.pop(context);
                            // Navigator.pushNamed(
                            //   context,
                            //   AppRoutes.registerTambahan,
                            // );
                            onAgree();
                          },
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: -20,
                    child: Material(
                      color: cs.surfaceContainerHighest,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.close, color: cs.onSurface),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  void _showExistBlockBottomSheet(
    BuildContext context, {
    required AccountExistence existence,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;

    String desc;
    switch (existence) {
      case AccountExistence.email:
        desc = 'Email yang kamu masukkan sudah terdaftar.';
        break;
      case AccountExistence.phone:
        desc = 'Nomor HP yang kamu masukkan sudah terdaftar.';
        break;
      case AccountExistence.both:
        desc = 'Email dan nomor HP yang kamu masukkan sudah terdaftar.';
        break;
      default:
        desc = '';
    }
    desc += '\nGunakan data lain, atau masuk ke akun kamu.';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) {
        return Wrap(
          children: [
            Container(
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              child: Stack(
                alignment: Alignment.topCenter,
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 60, 24, 30),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.info_outline, color: cs.error, size: 48),
                        const SizedBox(height: 16),
                        Text(
                          'Akun Sudah Terdaftar',
                          style: tt.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          desc,
                          textAlign: TextAlign.center,
                          style: tt.bodyMedium?.copyWith(
                            color: cs.onSurface.withValues(alpha: .8),
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Tombol: Ganti Email/No HP (tutup sheet, fokus ke field yang bermasalah)
                        AppButton.secondary(
                          label: existence == AccountExistence.phone
                              ? "Ganti Nomor HP"
                              : existence == AccountExistence.email
                              ? "Ganti Email"
                              : "Ganti Email / Nomor HP",
                          height: 50,
                          onPressed: () {
                            Navigator.pop(context);
                            // Fokus ke isian yang bermasalah. Tandanya dibaca
                            // dulu: dulu dihapus duluan, jadi selalu ke email.
                            // Pesan merah tetap tampil sampai isiannya diubah.
                            final target = _emailTaken || !_phoneTaken
                                ? _emailFocus
                                : _phoneFocus;
                            target.requestFocus();
                          },
                        ),
                        const SizedBox(height: 12),

                        // Tombol: Masuk (navigate ke halaman login)
                        AppButton(
                          label: "Masuk",
                          height: 50,
                          onPressed: () {
                            Navigator.pop(context);
                            // A15: email yang sudah diketik ikut terbawa.
                            Navigator.pushReplacementNamed(
                              context,
                              AppRoutes.login,
                              arguments: {
                                if (_emailTaken)
                                  'email': _emailController.text.trim(),
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: -20,
                    child: Material(
                      color: cs.surfaceContainerHighest,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.close, color: cs.onSurface),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // Prefix chip untuk field telepon
  Widget _phonePrefixChip(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      margin: const EdgeInsets.only(left: 12, right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isLight ? cs.surface : cs.surface.withValues(alpha: .2),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isLight ? .08 : .20),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _IdFlag(),
          const SizedBox(width: 8),
          Text(
            '+62',
            style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
    final iconColor = cs.onSurface.withValues(alpha: .7);

    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            enter(
              Text(
                "Daftar",
                style: tt.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 6),
            enter(
              Text(
                "Langkah 1 dari 2 · Isi nama, email, dan nomor HP kamu.",
                style: tt.bodyMedium?.copyWith(
                  color: cs.onSurface.withValues(alpha: .65),
                ),
              ),
            ),
            const SizedBox(height: 28),

            // Validasi tiap isian saat ditinggalkan (A10), semua saat Lanjutkan.
            Form(
              key: _formKey,
              child: AutofillGroup(
                child: Column(
                  children: [
                    enter(
                      TextFormField(
                        key: _namaFieldKey,
                        controller: _namaController,
                        focusNode: _namaFocus,
                        autovalidateMode: AutovalidateMode.onUnfocus,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        onFieldSubmitted: (_) => _emailFocus.requestFocus(),
                        decoration: formDecoration(
                          context,
                          label: "Nama Lengkap",
                          hint: "Nama sesuai KTP",
                          prefix: Icon(Icons.person_outline, color: iconColor),
                        ),
                        validator: _v([
                          Validators.required(),
                          Validators.minLength(2, 'Nama'),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 16),
                    enter(
                      TextFormField(
                        key: _emailFieldKey,
                        controller: _emailController,
                        focusNode: _emailFocus,
                        autovalidateMode: AutovalidateMode.onUnfocus,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        enableSuggestions: false,
                        autocorrect: false,
                        onChanged: (_) {
                          if (_emailTaken) {
                            _clearTakenFlags(email: true);
                            _emailFieldKey.currentState?.validate();
                          }
                        },
                        onFieldSubmitted: (_) => _phoneFocus.requestFocus(),
                        decoration: formDecoration(
                          context,
                          label: "Email",
                          hint: "nama@email.com",
                          prefix: Icon(Icons.email_outlined, color: iconColor),
                        ),
                        validator: _v([
                          Validators.required(),
                          Validators.email(),
                          (v) => _emailTaken
                              ? 'Email sudah terdaftar. Gunakan email lain atau masuk.'
                              : null,
                        ]),
                      ),
                    ),
                    const SizedBox(height: 16),
                    enter(
                      TextFormField(
                        key: _phoneFieldKey,
                        controller: _phoneController,
                        focusNode: _phoneFocus,
                        autovalidateMode: AutovalidateMode.onUnfocus,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [
                          AutofillHints.telephoneNumberNational,
                        ],
                        onChanged: (_) {
                          if (_phoneTaken) {
                            _clearTakenFlags(phone: true);
                            _phoneFieldKey.currentState?.validate();
                          }
                        },
                        onFieldSubmitted: (_) => _continue(),
                        decoration:
                            formDecoration(
                              context,
                              label: "Nomor HP",
                              hint: "812 3456 7890",
                              helper: "Boleh diawali 0, mis. 0812 3456 7890",
                            ).copyWith(
                              prefixIcon: _PrefixInset(
                                child: _phonePrefixChip(context),
                              ),
                            ),
                        validator: _v([
                          Validators.required(),
                          Validators.phoneID(),
                          (v) => _phoneTaken
                              ? 'Nomor HP sudah terdaftar. Gunakan nomor lain atau masuk.'
                              : null,
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 32),
            enter(
              AppButton(
                label: "Lanjutkan",
                loadingLabel: "Memeriksa…",
                loading: _checking,
                fontSize: 18,
                onPressed: _continue,
              ),
            ),
            const SizedBox(height: 12),
            enter(
              const AuthSwitchLink(
                question: 'Sudah punya akun?',
                action: 'Masuk',
                routeName: AppRoutes.login,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Bendera Indonesia digambar sendiri (dulu gambar dari internet: kosong
/// saat offline dan memanggil server pihak ketiga).
class _IdFlag extends StatelessWidget {
  const _IdFlag();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: Container(
        width: 20,
        height: 14,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black.withValues(alpha: .12)),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ColoredBox(color: Color(0xFFE70011))),
            Expanded(child: ColoredBox(color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

/// Menempatkan child sebagai prefixIcon tapi tetap menjaga ukuran standar input
class _PrefixInset extends StatelessWidget {
  final Widget child;
  const _PrefixInset({required this.child});

  @override
  Widget build(BuildContext context) {
    return Center(
      widthFactor: 1.0,
      child: Padding(padding: const EdgeInsets.only(left: 6), child: child),
    );
  }
}
