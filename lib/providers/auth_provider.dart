import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/core/session_events.dart';
import 'package:cuan_app/data/request/register_request.dart';
import 'package:cuan_app/data/request/update_me_request.dart';
import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/data/services/users_service.dart';
import 'package:cuan_app/pages/launch/otp_insert_page.dart';
import 'package:cuan_app/utils/phone_format.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/services/auth_service.dart';

enum AccountExistence { none, email, phone, both }

class AuthProvider extends ChangeNotifier {
  final TokenStorage _storage;
  late final AuthService _auth;
  late final UsersService _users;

  MeResponse? _me;
  bool _loading = false;

  // Kontak untuk langkah OTP. Sebelum OTP selesai belum ada token akses, jadi profil (/users/me)
  // belum bisa diambil; halaman pilih metode memakai data dari respons login ini.
  String? _otpEmail;
  String? _otpPhone;

  MeResponse? get me => _me;
  bool get loading => _loading;
  String? get otpEmail => _otpEmail;
  String? get otpPhone => _otpPhone;

  AuthProvider(
    this._storage, {
    AuthService? authService,
    UsersService? usersService,
  }) {
    _auth = authService ?? AuthService(_storage);
    _users = usersService ?? UsersService.fromStorage(_storage);
  }

  /// true = buka app dalam keadaan login.
  ///
  /// Sesi hanya dianggap tidak ada kalau belum selesai OTP / sudah logout (tanpa refresh token) atau
  /// server MENOLAKNYA. Tidak ada sinyal atau server bermasalah tidak mengeluarkan user: app tetap
  /// masuk, dan profil diambil lagi saat halaman membutuhkannya.
  Future<bool> bootstrap() async {
    if (!await _hasSession()) return false;
    try {
      _me = await _auth.me();
      notifyListeners();
      return true;
    } on DioException catch (e) {
      // 403 = akun dikunci. Token tidak dihapus: kalau kuncinya dibuka, user tidak perlu OTP lagi.
      if (e.response?.statusCode == 403) return false;
      // kalau server menolak refresh token, TokenRefresher sudah menghapusnya
      return _hasSession();
    } catch (_) {
      return _hasSession();
    }
  }

  /// Ada sesi tersimpan di HP (tanpa bertanya ke server). Dipakai splash
  /// kalau server lambat: buka app dari sesi lokal, profil menyusul.
  Future<bool> hasLocalSession() => _hasSession();

  Future<bool> _hasSession() async {
    try {
      final refresh = await _storage.getRefresh();
      return refresh != null && refresh.isNotEmpty;
    } catch (_) {
      return false; // penyimpanan aman tidak terbaca
    }
  }

  Future<String?> login(String email, String password) async {
    _loading = true;
    notifyListeners();
    try {
      final otp = await _auth.login(email: email, password: password);
      _otpEmail = email;
      _otpPhone = otp.phone;
      return null; // sukses; lanjut ke OTP
    } catch (e) {
      // Pesan dari backend (mis. password salah, akun terkunci) atau
      // jaringan; dulu semua kegagalan jadi satu kalimat yang sama.
      return friendlyError(e, fallback: 'Login gagal. Coba lagi.');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Keluar dari HP ini. Selesai begitu token di HP terhapus; server diberi
  /// tahu di belakang, jadi sinyal lemah tidak menahan user di halaman.
  Future<void> logout() async {
    await _auth.logout(waitForServer: false);
    _me = null;
    notifyListeners();
  }

  /// Server mencabut sesi ini (mis. akun masuk di perangkat lain); token di
  /// HP sudah dihapus oleh TokenRefresher.
  void sessionEnded() {
    if (_me == null) return;
    _me = null;
    notifyListeners();
  }

  /// Keluar dari semua perangkat. Galat dilempar (sesi di HP ini tetap ada).
  Future<void> logoutAllDevices() async {
    await SessionEvents.quietly(_auth.logoutAll);
    _me = null;
    notifyListeners();
  }

  /// Minta kode OTP: (challengeId, berlaku berapa detik, kode dev).
  /// Galat dilempar (mis. 429 "Tunggu 20 detik…") supaya halaman bisa
  /// menampilkan pesan backend dan menghitung mundur dari Retry-After.
  Future<(String, int, String?)> requestOtp(OtpVerificationType type) async {
    final kind = (type == OtpVerificationType.whatsapp) ? 'whatsapp' : 'email';
    final c = await _auth.requestOtp(kind);
    return (c.challengeId, c.expiresIn, c.codeDev);
  }

  /// Verifikasi OTP → simpan token via service; refresh profil biar state terisi.
  Future<bool> verifyOtp({
    required String challengeId,
    required String code,
  }) async {
    final ok = await _auth.verifyOtp(challengeId: challengeId, code: code);
    if (ok) {
      _otpEmail = _otpPhone = null;
      try {
        _me = await _auth.me(); // optional: tarik profil terbaru
        notifyListeners();
      } catch (_) {
        // abaikan bila /users/me belum siap
      }
    }
    return ok;
  }

  // ====== STATE REGISTER (multi-step) ======
  String? _regName;
  String? _regEmail;
  String? _regPhoneE164;

  void saveRegisterStep1({
    required String name,
    required String email,
    required String phoneRaw,
  }) {
    _regName = name.trim();
    _regEmail = email.trim();
    _regPhoneE164 = toE164ID(phoneRaw);
  }

  void resetRegisterDraft() {
    _regName = _regEmail = _regPhoneE164 = null;
    notifyListeners();
  }

  /// Daftar, lalu (kalau [autoLogin]) langsung masuk supaya bisa lanjut OTP.
  ///
  /// - `error` null: berhasil.
  /// - `registered` true tapi `error` terisi: akun SUDAH dibuat, hanya masuk
  ///   otomatis yang gagal -> arahkan ke halaman Masuk dengan [email] terisi
  ///   (jangan minta daftar ulang: email itu sekarang sudah terdaftar).
  Future<({String? error, bool registered, String? email})> submitRegister({
    required String password,
    String? username,
    String? birthPlace,
    String? birthDate, // "YYYY-MM-DD"
    String? domicile,
    bool autoLogin = false,
  }) async {
    if (_regName == null || _regEmail == null || _regPhoneE164 == null) {
      return (
        error: 'Data pendaftaran belum lengkap.',
        registered: false,
        email: null,
      );
    }

    final email = _regEmail!;
    _loading = true;
    notifyListeners();
    try {
      try {
        await _auth.register(
          RegisterRequest(
            name: _regName!,
            email: email,
            phone: _regPhoneE164!,
            password: password,
            username: username,
            birthPlace: birthPlace,
            birthDate: birthDate,
            domicile: domicile,
          ),
        );
      } catch (e) {
        return (
          error: friendlyError(e, fallback: 'Gagal daftar. Coba lagi.'),
          registered: false,
          email: email,
        );
      }
      resetRegisterDraft();

      if (autoLogin) {
        try {
          final otp = await _auth.login(email: email, password: password);
          _otpEmail = email;
          _otpPhone = otp.phone;
        } catch (e) {
          return (
            error: friendlyError(e, fallback: 'Belum bisa masuk otomatis.'),
            registered: true,
            email: email,
          );
        }
      }
      return (error: null, registered: true, email: email);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<String?> refreshMe() async {
    try {
      _me = await _users.me();
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyError(e, fallback: 'Profil belum bisa dimuat. Coba lagi.');
    }
  }

  Future<String?> updateProfile(UpdateMeRequest req) async {
    _loading = true;
    notifyListeners();
    try {
      try {
        await _users.updateMe(
          name: req.name,
          username: req.username,
          birthPlace: req.birthPlace,
          birthDate: req.birthDate,
          domicile: req.domicile,
          phone: req.phone,
        );
      } catch (e) {
        return friendlyError(e, fallback: 'Gagal menyimpan profil.');
      }
      try {
        // Sudah tersimpan; profil terbaru diambil dari server.
        _me = await _users.me();
      } catch (_) {
        // Tersimpan tapi belum bisa dimuat ulang: pasang perubahan yang
        // dikirim, supaya Profil tidak menampilkan data lama.
        _me = _me?.copyWith(
          name: req.name,
          birthPlace: req.birthPlace,
          birthDate: req.birthDate,
          domicile: req.domicile,
          phone: req.phone,
        );
      }
      return null;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<AccountExistence> checkAccountExistence({
    required String email,
    required String phoneRaw,
  }) async {
    final phoneE164 = toE164ID(phoneRaw);
    final res = await _auth.checkAccount(
      email: email.trim(),
      phoneE164: phoneE164,
    );
    final e = res.emailExists;
    final p = res.phoneExists;
    if (e && p) return AccountExistence.both;
    if (e) return AccountExistence.email;
    if (p) return AccountExistence.phone;
    return AccountExistence.none;
  }

  String get displayName {
    final n = _me?.name.trim();
    if (n != null && n.isNotEmpty) return n;
    final u = _me?.username?.trim();
    if (u != null && u.isNotEmpty) return u;
    final e = _me?.email.trim();
    if (e != null && e.isNotEmpty) return e.split('@').first;
    return 'User';
  }

  // String? get avatarUrl => _me?.avatarUrl;
}
