import 'package:cuan_app/config/api_paths.dart';
import 'package:cuan_app/data/core/api_client.dart';
import 'package:cuan_app/data/core/auth_interceptor.dart';
import 'package:cuan_app/data/model/chat_models.dart';
import 'package:dio/dio.dart';

/// Chat AI di server (MCP Invezgo + database). Backend hanya melayani superadmin.
class ChatService {
  final Dio _dio;
  ChatService(AuthInterceptor interceptor)
    : _dio = ApiClient.instance(interceptor);

  ChatThread _thread(Response<dynamic> res) =>
      ChatThread.fromJson(res.data as Map<String, dynamic>);

  Future<List<ChatSummary>> history() async {
    final res = await _dio.get(ApiPaths.aiChat);
    final items = (res.data as Map<String, dynamic>)['items'] as List;
    return [
      for (final item in items)
        ChatSummary.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<ChatThread> fetch(String chatId) async =>
      _thread(await _dio.get(ApiPaths.aiChatDetail(chatId)));

  /// Percakapan baru (memakai kredit AI); jawabannya dipantau dengan [fetch].
  Future<ChatThread> start(String message) async => _thread(
    await _dio.post(ApiPaths.aiChat, data: {'message': message}),
  );

  Future<ChatThread> send(String chatId, String message) async => _thread(
    await _dio.post(
      ApiPaths.aiChatMessages(chatId),
      data: {'message': message},
    ),
  );

  /// Simpan satu berita usulan sebagai berita pendukung.
  Future<ChatThread> saveProposal(String turnId, int index) async => _thread(
    await _dio.post(ApiPaths.aiChatSaveProposal(turnId, index)),
  );
}
