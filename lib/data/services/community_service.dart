
import 'package:cuan_app/config/api_paths.dart';
import 'package:cuan_app/data/core/api_client.dart';
import 'package:cuan_app/data/core/auth_interceptor.dart';
import 'package:cuan_app/data/model/community_models.dart';
import 'package:dio/dio.dart';

class CommunityService {
  final Dio _dio;
  CommunityService(AuthInterceptor interceptor)
      : _dio = ApiClient.instance(interceptor);

  Future<CommunityLinkResponse> getJoinLink() async {
    final res = await _dio.get(ApiPaths.communityLink);
    return CommunityLinkResponse.fromJson(res.data as Map<String, dynamic>);
  }

  /// Link bot Telegram (kode 5 menit) untuk member aktif; bot lalu mencocokkan nomor HP.
  Future<TelegramStartResponse> startTelegramJoin() async {
    final res = await _dio.post(ApiPaths.communityTelegramStart);
    return TelegramStartResponse.fromJson(res.data as Map<String, dynamic>);
  }
}