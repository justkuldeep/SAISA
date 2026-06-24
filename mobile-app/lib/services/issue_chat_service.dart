import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/issue_chat_model.dart';

class IssueChatService {
  final _api = ApiClient();

  /// GET /issue-chat/my — activity log list
  Future<List<IssueChatListItem>> getMyChatList() async {
    try {
      final res = await _api.get('/issue-chat/my');
      final raw = res.data['data']['chats'] as List? ?? [];
      return raw
          .map((e) => IssueChatListItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load chat list: $e');
    }
  }

  /// GET /issue-chat/:requestId — get or create thread
  Future<IssueChat> getOrCreateChat(String requestId) async {
    try {
      final res = await _api.get('/issue-chat/$requestId');
      return IssueChat.fromJson(
          Map<String, dynamic>.from(res.data['data']['chat']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load chat: $e');
    }
  }

  /// POST /issue-chat/:requestId/message — send a message
  Future<ChatMessage> sendMessage(String requestId, String text) async {
    try {
      final res = await _api
          .post('/issue-chat/$requestId/message', data: {'text': text});
      return ChatMessage.fromJson(
          Map<String, dynamic>.from(res.data['data']['message']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// POST /issue-chat/:requestId/join — get socket room name
  Future<Map<String, dynamic>> joinChatRoom(String requestId) async {
    try {
      final res = await _api.post('/issue-chat/$requestId/join');
      return Map<String, dynamic>.from(res.data['data']);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// PUT /issue-chat/:requestId/resolve — resolve chat (faculty/coordinator)
  Future<void> resolveChat(String requestId) async {
    try {
      await _api.put('/issue-chat/$requestId/resolve');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
