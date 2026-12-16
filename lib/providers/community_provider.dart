import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/services/community_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Pembuka link di luar app; bisa diganti di tes.
typedef UrlLauncher = Future<bool> Function(Uri uri);

Future<bool> _openExternal(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

const _joinFallback = 'Gagal membuka Telegram.';

class CommunityProvider extends ChangeNotifier {
  final CommunityService _svc;
  final UrlLauncher _launch;
  CommunityProvider(this._svc, {UrlLauncher? launcher})
    : _launch = launcher ?? _openExternal;

  /// true selama meminta link bot dan membuka Telegram.
  bool joining = false;

  /// Minta link bot Telegram (berlaku 5 menit) lalu buka Telegram.
  /// Hasil null kalau berhasil, selain itu pesan galat untuk ditampilkan.
  Future<String?> joinTelegram() async {
    if (joining) return null;
    joining = true;
    notifyListeners();
    try {
      final res = await _svc.startTelegramJoin();
      final uri = Uri.tryParse(res.botLink);
      if (uri == null || !await _launch(uri)) return _joinFallback;
      return null;
    } on DioException catch (e) {
      // friendlyError menyamakan semua 5xx jadi "Server sedang bermasalah"; 503 di sini berarti
      // grup belum disiapkan, jadi pesan server yang lebih jelas dipakai.
      if (e.response?.statusCode == 503) {
        final detail = apiDetailMessage(e);
        if (detail != null) return detail;
      }
      return friendlyError(e, fallback: _joinFallback);
    } catch (e) {
      return friendlyError(e, fallback: _joinFallback);
    } finally {
      joining = false;
      notifyListeners();
    }
  }
}
