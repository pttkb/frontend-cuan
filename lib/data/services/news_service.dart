import 'package:cuan_app/config/api_paths.dart';
import 'package:cuan_app/data/core/api_client.dart';
import 'package:cuan_app/data/core/auth_interceptor.dart';
import 'package:cuan_app/data/model/news_models.dart';
import 'package:dio/dio.dart';

/// News untuk semua user (tanpa AI). Berita dengan AI ada di ScreeningService dan ChatService.
class NewsService {
  NewsService(AuthInterceptor itc) : _dio = ApiClient.instance(itc);
  NewsService.withDio(this._dio);

  final Dio _dio;

  Future<NewsListResponse> list({
    String kind = 'all', // all | news | disclosure
    String ticker = '',
    int limit = 20,
    String? cursor,
  }) async {
    final res = await _dio.get(
      ApiPaths.news,
      queryParameters: {
        'kind': kind,
        'limit': limit,
        if (ticker.isNotEmpty) 'ticker': ticker,
        'cursor': ?cursor,
      },
    );
    return NewsListResponse.fromJson(res.data as Map<String, dynamic>);
  }
}
