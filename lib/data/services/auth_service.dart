import 'package:cuan_app/config/api_paths.dart';
import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/request/register_request.dart';
import 'package:cuan_app/data/request/update_me_request.dart';
import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/data/response/otp_login_response.dart';
import 'package:cuan_app/data/response/register_response.dart';
import 'package:cuan_app/data/response/token_pair_response.dart';
import 'package:cuan_app/data/response/update_me_response.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:cuan_app/data/core/api_client.dart';
import 'package:cuan_app/data/core/auth_interceptor.dart';
import 'package:cuan_app/data/core/token_storage.dart';

class AuthService {
  final Dio _dio;
  final TokenStorage _storage;

  AuthService._(this._dio, this._storage);

  factory AuthService(TokenStorage storage) {
    // Refresh token ditukar lewat TokenRefresher (satu panggilan bersama untuk semua request)
    final interceptor = AuthInterceptor.withRefresh(storage);
    final dio = ApiClient.instance(interceptor);
    return AuthService._(dio, storage);
  }

  /// Khusus test: pakai Dio sendiri (server tiruan).
  @visibleForTesting
  AuthService.withDio(this._dio, this._storage);

  Future<OtpLoginResponse> login({
    required String email,
    required String password,
  }) async {
    final res = await _dio.post(
      ApiPaths.login,
      data: {'email': email, 'password': password},
    );
    final otp = OtpLoginResponse.fromJson(res.data as Map<String, dynamic>);
    // Token ini hanya diterima /auth/otp/request (tanpa refresh token); token akses
    // sungguhan baru ada setelah verifyOtp().
    await _storage.saveTokens(access: otp.otpToken, refresh: '');
    return otp;
  }

  /// Keluar dari HP ini: token di HP dihapus, lalu sesi dicabut di server
  /// (refresh dan access token langsung tidak berlaku). Gagal atau lambatnya
  /// server tidak menahan user. [waitForServer] false: selesai begitu token
  /// di HP terhapus, server diberi tahu di belakang (paling lama [timeout]).
  Future<void> logout({
    Duration timeout = const Duration(seconds: 4),
    bool waitForServer = true,
  }) async {
    final refresh = await _storage.getRefresh();
    // Hapus dulu, baru beri tahu server: request lain yang masih berjalan
    // tidak lagi me-refresh sesi yang sedang dicabut (dan tidak memunculkan
    // pesan "sesi berakhir" sesudah user sendiri menekan Keluar).
    await _storage.clear();
    if (refresh == null || refresh.isEmpty) return;
    final server = _dio
        .post(ApiPaths.logout, data: {'Refresh_token': refresh})
        .timeout(timeout)
        .then<void>((_) {}, onError: (_) {});
    if (waitForServer) await server;
  }

  /// Keluar dari semua perangkat, termasuk HP ini. Gagal dilempar (token di
  /// HP tidak dihapus), supaya user tahu perangkat lain belum keluar.
  Future<void> logoutAll() async {
    await _dio.post(ApiPaths.logoutAll);
    await _storage.clear();
  }

  Future<MeResponse> me() async {
    final res = await _dio.get(ApiPaths.me);
    return MeResponse.fromJson(res.data);
  }

  Future<RegisterResponse> register(RegisterRequest req) async {
    try {
      final res = await _dio.post(ApiPaths.register, data: req.toJson());
      return RegisterResponse.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception(apiDetailMessage(e) ?? 'Gagal daftar. Coba lagi');
    }
  }

  Future<UpdateMeResponse> updateMe(UpdateMeRequest req) async {
    final res = await _dio.put(ApiPaths.updateMe, data: req.toJson());
    return UpdateMeResponse.fromJson(res.data as Map<String, dynamic>);
  }

  // (opsional) watchlist
  Future<List<dynamic>> myWatchlist() async {
    final res = await _dio.get(ApiPaths.myWatchlist);
    // return res.data
    //     as List<dynamic>; // bisa bikin model StockListItem kalau mau
    final list = (res.data as List).cast<Map<String, dynamic>>();
    return list.map(StockListItem.fromJson).toList();
  }

  Future<void> addWatchlist(String ticker) async {
    await _dio.post(ApiPaths.myWatchlist, data: {"ticker": ticker});
  }

  Future<void> deleteWatchlist(String ticker) async {
    await _dio.delete(ApiPaths.deleteWatch(ticker));
  }

  Future<CheckAccountResponse> checkAccount({
    required String email,
    required String phoneE164,
  }) async {
    try {
      final res = await _dio.post(
        ApiPaths.authCheck,
        data: {'email': email.trim().toLowerCase(), 'phone': phoneE164},
      );
      return CheckAccountResponse.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception(apiDetailMessage(e) ?? 'Gagal memeriksa akun');
    }
  }
}

class OtpChallenge {
  final String challengeId;
  final int expiresIn;
  final String? codeDev;
  OtpChallenge(this.challengeId, this.expiresIn, this.codeDev);
}

extension OtpEndpoints on AuthService {
  Future<OtpChallenge> requestOtp(String type) async {
    // Contoh: POST /auth/otp/request { "type": "email"|"whatsapp" }
    final res = await _dio.post('/auth/otp/request', data: {'type': type});
    final data = res.data as Map<String, dynamic>;
    return OtpChallenge(
      data['challenge_id'] as String,
      (data['expires_in'] as num).toInt(),
      data['code_dev'] as String?,
    );
  }

  Future<bool> verifyOtp({
    required String challengeId,
    required String code,
  }) async {
    // Contoh: POST /auth/otp/verify { "challenge_id": "...", "code": "123456" }
    // Balasan: TokenPairResponse (Access_token, Refresh_token, expires_in)
    // device_id: batas perangkat per akun; HP yang sama login lagi tidak
    // dihitung perangkat baru.
    final deviceId = await _storage.deviceId();
    final res = await _dio.post(
      '/auth/otp/verify',
      data: {'challenge_id': challengeId, 'code': code, 'device_id': ?deviceId},
    );
    final tp = TokenPairResponse.fromJson(res.data);
    await _storage.saveTokens(access: tp.accessToken, refresh: tp.refreshToken);
    return true;
  }
}

class CheckAccountResponse {
  final bool emailExists;
  final bool phoneExists;
  CheckAccountResponse({required this.emailExists, required this.phoneExists});

  factory CheckAccountResponse.fromJson(Map<String, dynamic> json) {
    return CheckAccountResponse(
      emailExists: (json['email_exists'] as bool?) ?? false,
      phoneExists: (json['phone_exists'] as bool?) ?? false,
    );
  }
}

extension PasswordResetEndpoints on AuthService {
  /// true kalau email boleh reset password lewat app: terdaftar, aktif, dan role "user".
  /// Akun staf (superadmin/admin/dll) dianggap tidak terdaftar -> reset lewat dashboard admin.
  Future<bool> isEmailRegistered(String email) async {
    final res = await _dio.post(
      '/auth/forgot-password/check',
      data: {'email': email.trim().toLowerCase()},
    );
    final data = res.data;
    return data is Map && data['eligible'] == true;
  }

  /// Minta link atur ulang password dikirim ke email.
  /// Backend selalu membalas pesan yang sama (terdaftar atau tidak) supaya tidak bisa dipakai
  /// menebak email mana yang punya akun; password diganti lewat halaman web dari link di email.
  Future<String> forgotPassword(String email) async {
    final res = await _dio.post(
      '/auth/forgot-password',
      data: {'email': email.trim()},
    );
    final data = res.data;
    return (data is Map ? data['message'] as String? : null) ??
        'Jika email terdaftar, tautan untuk mengatur ulang password telah dikirim.';
  }
}
