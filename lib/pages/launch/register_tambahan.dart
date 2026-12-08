import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/auth_banners.dart';
import 'package:cuan_app/components/shake.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/pages/launch/otp_insert_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/utils/form_styles.dart';
import 'package:cuan_app/utils/mask.dart';
import 'package:cuan_app/utils/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

const _bulan = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// "21 Mei 1990"
String formatTanggalLahir(DateTime d) =>
    '${d.day} ${_bulan[d.month - 1]} ${d.year}';

/// Daftar langkah 2: buat password (wajib). Data profil boleh dikosongkan
/// dan dilengkapi nanti di Edit Profil (A18).
class RegisterTambahan extends StatefulWidget {
  const RegisterTambahan({super.key});

  @override
  State<RegisterTambahan> createState() => _RegisterTambahanState();
}

class _RegisterTambahanState extends State<RegisterTambahan> {
  final _formKey = GlobalKey<FormState>();

  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _usernameController = TextEditingController();
  final _dobController = TextEditingController(); // teks "21 Mei 1990"
  final _pobController = TextEditingController();
  final _domicileController = TextEditingController();

  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  final _usernameFocus = FocusNode();
  final _pobFocus = FocusNode();
  final _domicileFocus = FocusNode();

  DateTime? _dob;
  bool _isPasswordVisible = false;
  bool _isConfirmVisible = false;
  bool _submitting = false;
  String? _error;
  int _shake = 0;

  @override
  void dispose() {
    for (final c in [
      _passwordController,
      _confirmController,
      _usernameController,
      _dobController,
      _pobController,
      _domicileController,
    ]) {
      c.dispose();
    }
    for (final f in [
      _passwordFocus,
      _confirmFocus,
      _usernameFocus,
      _pobFocus,
      _domicileFocus,
    ]) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 20, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Pilih tanggal lahir',
      // Mulai dari ketik tanggal terasa lambat untuk tahun lahir; kalender
      // dengan pilihan tahun lebih cepat.
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null && mounted) {
      setState(() {
        _dob = picked;
        _dobController.text = formatTanggalLahir(picked);
      });
    }
  }

  String? _trimOrNull(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    final d = _dob;
    final res = await context.read<AuthProvider>().submitRegister(
      password: _passwordController.text,
      username: _trimOrNull(_usernameController),
      birthPlace: _trimOrNull(_pobController),
      birthDate: d == null
          ? null
          : '${d.year.toString().padLeft(4, '0')}-'
                '${d.month.toString().padLeft(2, '0')}-'
                '${d.day.toString().padLeft(2, '0')}',
      domicile: _trimOrNull(_domicileController),
      autoLogin: true, // langsung lanjut ke kode OTP
    );
    if (!mounted) return;
    setState(() => _submitting = false);

    // Halaman Daftar dibuang dari tumpukan: tombol back tidak kembali ke
    // form yang sudah terkirim (A13).
    bool keep(Route<dynamic> r) =>
        r.settings.name == AppRoutes.launch || r.isFirst;

    if (res.error == null) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.otpInsert,
        keep,
        arguments: {
          'type': OtpVerificationType.email,
          'contact': maskEmail(res.email),
          'notice':
              'Akun berhasil dibuat. Masukkan kode dari email '
              'untuk masuk.',
        },
      );
    } else if (res.registered) {
      // Akun sudah dibuat, hanya masuk otomatis yang gagal.
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.login,
        keep,
        arguments: {
          'email': res.email,
          'notice': 'Akun berhasil dibuat. Masukkan password untuk masuk.',
        },
      );
    } else {
      HapticFeedback.mediumImpact();
      setState(() {
        _error = res.error;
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
      step: const Duration(milliseconds: 35),
      duration: const Duration(milliseconds: 320),
      offset: 10,
      child: child,
    );

    InputDecoration optional(String label, String hint, IconData icon) =>
        formDecoration(
          context,
          label: '$label (opsional)',
          hint: hint,
          prefix: Icon(icon, color: iconColor),
        );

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
                'Buat Password',
                style: tt.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 6),
            enter(
              Text(
                'Langkah 2 dari 2 · Buat password untuk akun kamu. '
                'Data profil boleh diisi sekarang atau nanti.',
                style: tt.bodyMedium?.copyWith(
                  color: cs.onSurface.withValues(alpha: .65),
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 28),
            Form(
              key: _formKey,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    enter(
                      TextFormField(
                        controller: _passwordController,
                        focusNode: _passwordFocus,
                        autovalidateMode: AutovalidateMode.onUnfocus,
                        obscureText: !_isPasswordVisible,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _confirmFocus.requestFocus(),
                        decoration: formDecoration(
                          context,
                          label: 'Password',
                          hint: 'Minimal 8 karakter',
                          helper: 'Minimal 8 karakter',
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
                    const SizedBox(height: 16),
                    enter(
                      TextFormField(
                        controller: _confirmController,
                        focusNode: _confirmFocus,
                        autovalidateMode: AutovalidateMode.onUnfocus,
                        obscureText: !_isConfirmVisible,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _usernameFocus.requestFocus(),
                        decoration: formDecoration(
                          context,
                          label: 'Ulangi Password',
                          hint: 'Ketik ulang password',
                          prefix: Icon(Icons.lock_outline, color: iconColor),
                          suffix: PasswordVisibilityToggle(
                            visible: _isConfirmVisible,
                            onPressed: () => setState(
                              () => _isConfirmVisible = !_isConfirmVisible,
                            ),
                          ),
                        ),
                        validator: (v) =>
                            Validators.required()(v) ??
                            Validators.match(
                              _passwordController,
                              'Password tidak sama',
                            )(v),
                      ),
                    ),
                    const SizedBox(height: 28),
                    enter(
                      Text(
                        'Profil (opsional)',
                        style: tt.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    enter(
                      TextFormField(
                        controller: _usernameController,
                        focusNode: _usernameFocus,
                        autovalidateMode: AutovalidateMode.onUnfocus,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.newUsername],
                        onFieldSubmitted: (_) => _pobFocus.requestFocus(),
                        decoration: optional(
                          'Username',
                          'mis. albert_cuan',
                          Icons.alternate_email,
                        ),
                        validator: (v) => (v ?? '').trim().isEmpty
                            ? null
                            : Validators.minLength(3, 'Username')(v),
                      ),
                    ),
                    const SizedBox(height: 16),
                    enter(
                      TextFormField(
                        controller: _dobController,
                        readOnly: true,
                        onTap: _pickDate,
                        decoration:
                            optional(
                              'Tanggal Lahir',
                              'Pilih tanggal',
                              Icons.calendar_today_outlined,
                            ).copyWith(
                              suffixIcon: _dob == null
                                  ? null
                                  : IconButton(
                                      tooltip: 'Hapus tanggal lahir',
                                      icon: Icon(Icons.close, color: iconColor),
                                      onPressed: () => setState(() {
                                        _dob = null;
                                        _dobController.clear();
                                      }),
                                    ),
                            ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    enter(
                      TextFormField(
                        controller: _pobController,
                        focusNode: _pobFocus,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        onFieldSubmitted: (_) => _domicileFocus.requestFocus(),
                        decoration: optional(
                          'Tempat Lahir',
                          'mis. Surabaya',
                          Icons.location_on_outlined,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    enter(
                      TextFormField(
                        controller: _domicileController,
                        focusNode: _domicileFocus,
                        textInputAction: TextInputAction.done,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.addressCity],
                        onFieldSubmitted: (_) => _submit(),
                        decoration: optional(
                          'Domisili',
                          'Kota tempat tinggal',
                          Icons.home_outlined,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: _error == null
                  ? const SizedBox(width: double.infinity, height: 32)
                  : Padding(
                      padding: const EdgeInsets.only(top: 20, bottom: 16),
                      child: Shake(
                        trigger: _shake,
                        child: AuthErrorBanner(text: _error!),
                      ),
                    ),
            ),
            enter(
              AppButton(
                label: 'Daftar',
                loadingLabel: 'Mendaftarkan…',
                loading: _submitting,
                fontSize: 18,
                onPressed: _submit,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
