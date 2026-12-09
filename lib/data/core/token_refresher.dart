import 'package:cuan_app/config/api_paths.dart';
import 'package:cuan_app/config/app_config.dart';
import 'package:cuan_app/data/core/session_events.dart';
import 'package:cuan_app/data/core/token_storage.dart';
import 'package:cuan_app/data/response/refresh_response.dart';
import 'package:dio/dio.dart';

/// Satu-satunya tempat yang menukar refresh token dengan access token baru.
///
/// Single-flight: kalau banyak request kena 401 bersamaan (mis. home membuka puluhan request),
/// semuanya menunggu SATU panggilan /auth/refresh yang sama, lalu masing-masing mengulang request-nya.
class TokenRefresher {
  TokenRefresher._();

  static Future<String?>? _inFlight;

  /// Access token baru, atau null kalau tidak bisa di-refresh.
  /// Kalau server mengirim refresh token pengganti, itu yang disimpan (masa sesi ikut diperpanjang).
  /// Token di storage hanya dihapus kalau server MENOLAK refresh token (400/401/403). Gagal karena
  /// jaringan, timeout, 5xx, atau 422 tidak menghapus token, jadi user tidak ter-logout hanya karena
  /// sinyal jelek.
  /// Kalau selama menunggu balasan sesinya sudah berganti (logout / login ulang), hasilnya dibuang.
  static Future<String?> refresh(TokenStorage storage, {Dio? client}) {
    return _inFlight ??= _run(
      storage,
      client,
    ).whenComplete(() => _inFlight = null);
  }

  static Future<String?> _run(TokenStorage storage, Dio? client) async {
    final refreshToken = await storage.getRefresh();
    if (refreshToken == null || refreshToken.isEmpty) return null;

    final dio =
        client ??
        Dio(
          BaseOptions(
            baseUrl: AppConfig.baseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
            headers: {'Content-Type': 'application/json'},
          ),
        );
    try {
      final res = await dio.post(
        ApiPaths.refresh,
        data: {'Refresh_token': refreshToken},
      );
      final rr = RefreshResponse.fromJson(res.data as Map<String, dynamic>);
      // jangan hidupkan lagi sesi yang baru saja di-logout, atau timpa login yang lebih baru
      if (await storage.getRefresh() != refreshToken) return null;
      final replacement = rr.refreshToken;
      await storage.saveTokens(
        access: rr.accessToken,
        refresh: (replacement == null || replacement.isEmpty)
            ? refreshToken
            : replacement,
      );
      return rr.accessToken;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if ((code == 400 || code == 401 || code == 403) &&
          await storage.getRefresh() == refreshToken) {
        await storage.clear();
        final reason = e.response?.headers.value('x-session-ended');
        // "logout"/"relogin": sesi ini sendiri yang keluar atau login ulang,
        // bukan dikeluarkan pihak lain; tidak perlu pesan.
        if (reason != 'logout' && reason != 'relogin') {
          SessionEvents.emit(SessionEnded(reason));
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
