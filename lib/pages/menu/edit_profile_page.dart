import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/auth_banners.dart';
import 'package:cuan_app/components/shake.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/data/request/update_me_request.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/utils/date_id.dart';
import 'package:cuan_app/utils/form_styles.dart';
import 'package:cuan_app/utils/phone_format.dart';
import 'package:cuan_app/utils/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// Ubah Profil (E11, E23). Disimpan di halaman ini: tombol loading, kalau
/// gagal tetap di sini dengan pesan dari backend, isian tidak hilang. Hanya
/// isian yang berubah yang dikirim. Selesai -> `Navigator.pop(context, true)`.
///
/// Setiap simpan lewat konfirmasi, karena setelahnya seluruh profil terkunci
/// beberapa hari (lama kunci dari server). Selama terkunci isian hanya bisa dibaca.
///
/// Data awal dari argumen route (Map: name, username, birthPlace, birthDate,
/// domicile, phone) atau, tanpa argumen, dari profil di [AuthProvider].
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _Initial {
  const _Initial({
    this.name = '',
    this.username = '',
    this.birthPlace = '',
    this.birthDate,
    this.domicile = '',
    this.phone = '',
  });
  final String name, username, birthPlace, domicile, phone;
  final DateTime? birthDate;
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _placeCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _domCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _placeFocus = FocusNode();
  final _domFocus = FocusNode();
  final _phoneFocus = FocusNode();

  _Initial _initial = const _Initial();
  DateTime? _birthDate;
  bool _filled = false;
  bool _saving = false;
  bool _done = false; // tersimpan: keluar tanpa tanya "Buang perubahan?"
  String? _error;
  int _shake = 0;
  // Kunci dari profil server: tanggal ISO kunci berakhir (null = tidak terkunci) dan lama kunci (hari).
  String? _lockedUntil;
  String? _phoneLockedUntil; // hanya nomor HP (dari daftar akun atau diganti admin)
  int _lockDays = 0;

  bool get _locked => _lockedUntil != null;
  bool get _phoneLocked => _locked || _phoneLockedUntil != null;

  /// Kotak di atas isian: tanggal kunci berakhir, atau aturannya sebelum user mulai mengubah.
  String? get _lockNotice {
    if (_locked) {
      final tanggal = formatTanggalIso(_lockedUntil) ?? _lockedUntil;
      return 'Profil bisa diubah lagi mulai $tanggal. '
          'Kalau ada yang perlu segera diperbaiki, hubungi admin.';
    }
    if (_lockDays > 0) {
      return 'Profil hanya bisa diubah sekali tiap $_lockDays hari. '
          'Periksa semua data dulu sebelum menyimpan.';
    }
    return null;
  }

  String? get _phoneHelper {
    if (_locked || _phoneLockedUntil == null) return null;
    final tanggal = formatTanggalIso(_phoneLockedUntil) ?? _phoneLockedUntil;
    return 'Bisa diganti lagi mulai $tanggal. Kalau nomor kamu hilang, hubungi admin.';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Bisa terpanggil berkali-kali (mis. keyboard muncul): isi sekali saja,
    // supaya ketikan user tidak tertimpa data lama.
    if (_filled) return;
    _filled = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      String a(String k) => (args[k] as String?)?.trim() ?? '';
      _initial = _Initial(
        name: a('name'),
        username: a('username'),
        birthPlace: a('birthPlace'),
        birthDate: DateTime.tryParse(a('birthDate')),
        domicile: a('domicile'),
        phone: a('phone'),
      );
    } else {
      final me = context.read<AuthProvider>().me;
      _initial = _Initial(
        name: me?.name.trim() ?? '',
        username: me?.username?.trim() ?? '',
        birthPlace: me?.birthPlace?.trim() ?? '',
        birthDate: DateTime.tryParse(me?.birthDate ?? ''),
        domicile: me?.domicile?.trim() ?? '',
        phone: me?.phone?.trim() ?? '',
      );
      _lockedUntil = me?.profileChangeAvailableOn;
      _lockDays = me?.profileChangeCooldownDays ?? 0;
      _phoneLockedUntil = me?.phoneChangeAvailableOn;
    }
    _nameCtrl.text = _initial.name;
    _userCtrl.text = _initial.username.isEmpty ? '' : _initial.username;
    _placeCtrl.text = _initial.birthPlace;
    _domCtrl.text = _initial.domicile;
    _phoneCtrl.text = _initial.phone.isEmpty
        ? ''
        : formatPhoneID(_initial.phone);
    _setDate(_initial.birthDate);
    for (final c in [_nameCtrl, _placeCtrl, _domCtrl, _phoneCtrl]) {
      c.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _userCtrl,
      _placeCtrl,
      _dateCtrl,
      _domCtrl,
      _phoneCtrl,
    ]) {
      c.dispose();
    }
    _placeFocus.dispose();
    _domFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  void _onChanged() {
    setState(() => _error = null); // tombol Simpan aktif/nonaktif ikut berubah
  }

  void _setDate(DateTime? d) {
    _birthDate = d == null ? null : DateTime(d.year, d.month, d.day);
    _dateCtrl.text = _birthDate == null ? '' : formatTanggal(_birthDate!);
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 20, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Pilih tanggal lahir',
      initialDatePickerMode: _birthDate == null
          ? DatePickerMode.year
          : DatePickerMode.day,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _setDate(picked);
      _error = null;
    });
  }

  String _phoneE164(String text) =>
      text.trim().isEmpty ? '' : toE164ID(text.trim());

  /// Isian yang berubah dibanding data awal.
  UpdateMeRequest? _changes() {
    String? diff(String now, String before) =>
        now.trim() == before.trim() ? null : now.trim();
    final dateNow = _birthDate == null ? null : isoDate(_birthDate!);
    final dateBefore = _initial.birthDate == null
        ? null
        : isoDate(_initial.birthDate!);
    final req = UpdateMeRequest(
      name: diff(_nameCtrl.text, _initial.name),
      // String kosong = dikosongkan (backend menyimpan apa adanya).
      birthPlace: diff(_placeCtrl.text, _initial.birthPlace),
      domicile: diff(_domCtrl.text, _initial.domicile),
      birthDate: dateNow != dateBefore ? dateNow : null,
      phone: _phoneE164(_phoneCtrl.text) == _phoneE164(_initial.phone)
          ? null
          : _phoneE164(_phoneCtrl.text),
    );
    return req.toJson().isEmpty ? null : req;
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final req = _changes();
    if (req == null) return;
    // Setelah tersimpan seluruh profil terkunci; konfirmasi supaya salah ketik tidak ikut terkunci.
    if (await _confirmSave() != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await context.read<AuthProvider>().updateProfile(req);
    if (!mounted) return;
    setState(() => _saving = false);
    if (err == null) {
      setState(() => _done = true);
      Navigator.pop(context, true);
    } else {
      HapticFeedback.mediumImpact();
      setState(() {
        _error = err;
        _shake++;
      });
    }
  }

  Future<bool?> _confirmSave() => showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text(
        'Apakah kamu yakin akan mengubah profil kamu?',
        style: TextStyle(fontSize: 20, height: 1.35),
      ),
      content: _lockDays > 0
          ? Text(
              '(Kamu tidak akan bisa mengganti profil sampai $_lockDays hari ke depan)',
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: .65),
              ),
            )
          : null,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Periksa lagi'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );

  Future<bool> _confirmDiscard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buang perubahan?'),
        content: const Text('Perubahan yang belum disimpan akan hilang.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Lanjut mengubah'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Buang'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final iconColor = cs.onSurface.withValues(alpha: .7);
    final dirty = _changes() != null;

    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 30),
      duration: const Duration(milliseconds: 300),
      offset: 8,
      child: child,
    );

    InputDecoration deco(
      String label,
      String hint,
      IconData icon, {
      String? helper,
    }) => formDecoration(
      context,
      label: label,
      hint: hint,
      helper: helper,
      prefix: Icon(icon, color: iconColor),
    );

    return PopScope(
      canPop: !dirty || _done,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Ubah Profil')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (_lockNotice case final notice?) ...[
                enter(
                  NoticeBanner(
                    text: notice,
                    icon: _locked ? Icons.lock_outline : Icons.info_outline,
                  ),
                ),
                const SizedBox(height: 20),
              ],
              enter(
                TextFormField(
                  controller: _nameCtrl,
                  readOnly: _locked,
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: deco(
                    'Nama Lengkap',
                    'Nama sesuai KTP',
                    Icons.person_outline,
                  ),
                  validator: (v) =>
                      Validators.required()(v) ??
                      Validators.minLength(2, 'Nama')(v),
                ),
              ),
              const SizedBox(height: 16),
              // Backend belum menerima perubahan username (PUT /users/me),
              // jadi ditampilkan saja; dulu ketikan di sini diam-diam hilang.
              enter(
                TextFormField(
                  controller: _userCtrl,
                  readOnly: true,
                  enableInteractiveSelection: true,
                  decoration:
                      deco(
                        'Username',
                        'Belum diisi',
                        Icons.alternate_email,
                        helper: 'Username belum bisa diubah dari app.',
                      ).copyWith(
                        filled: true,
                        fillColor: cs.surfaceContainerHighest.withValues(
                          alpha: .5,
                        ),
                      ),
                ),
              ),
              const SizedBox(height: 16),
              enter(
                TextFormField(
                  controller: _phoneCtrl,
                  focusNode: _phoneFocus,
                  readOnly: _phoneLocked,
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  onFieldSubmitted: (_) => _placeFocus.requestFocus(),
                  decoration: deco(
                    'Nomor HP',
                    '0812 3456 7890',
                    Icons.phone_outlined,
                    helper: _phoneHelper,
                  ),
                  // Terkunci: nomor tidak bisa diubah user, jadi jangan menghalangi simpan field lain
                  // (mis. nomor dari admin yang formatnya tidak dikenali app).
                  validator: (v) => _phoneLocked
                      ? null
                      : Validators.required()(v) ?? Validators.phoneID()(v),
                ),
              ),
              const SizedBox(height: 16),
              enter(
                TextFormField(
                  controller: _dateCtrl,
                  readOnly: true,
                  onTap: _locked ? null : _pickBirthDate,
                  decoration: deco(
                    'Tanggal Lahir',
                    'Pilih tanggal',
                    Icons.calendar_today_outlined,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              enter(
                TextFormField(
                  controller: _placeCtrl,
                  focusNode: _placeFocus,
                  readOnly: _locked,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  onFieldSubmitted: (_) => _domFocus.requestFocus(),
                  decoration: deco(
                    'Tempat Lahir',
                    'mis. Surabaya',
                    Icons.location_on_outlined,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              enter(
                TextFormField(
                  controller: _domCtrl,
                  focusNode: _domFocus,
                  readOnly: _locked,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.addressCity],
                  onFieldSubmitted: (_) => _save(),
                  decoration: deco(
                    'Domisili',
                    'Kota tempat tinggal',
                    Icons.home_outlined,
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: _error == null
                    ? const SizedBox(width: double.infinity, height: 28)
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
                  label: _locked
                      ? 'Profil terkunci'
                      : dirty
                      ? 'Simpan'
                      : 'Belum ada perubahan',
                  loadingLabel: 'Menyimpan…',
                  loading: _saving,
                  onPressed: dirty ? _save : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
