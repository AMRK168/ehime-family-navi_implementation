import '../../domain/models/chat_message.dart';
import 'api_client.dart';

class AwsChatService {
  final ApiClient _client;

  AwsChatService(this._client);

  Future<SendMessageResponse> sendMessage(String groupId, String content) async {
    final response = await _client.post<Map<String, dynamic>>(
      '/groups/$groupId/messages',
      data: {'content': content},
    );
    return SendMessageResponse.fromJson(response);
  }

  Future<List<ChatMessage>> getMessages(String groupId, {int limit = 50}) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/groups/$groupId/messages',
      queryParameters: {'limit': limit},
    );
    final items = response['items'] as List<dynamic>? ?? [];
    return items
        .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>, groupId))
        .toList();
  }

  Future<List<ChatMessage>> getMessagesBefore(
    String groupId,
    String beforeId, {
    int limit = 50,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/groups/$groupId/messages',
      queryParameters: {'before': beforeId, 'limit': limit},
    );
    final items = response['items'] as List<dynamic>? ?? [];
    return items
        .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>, groupId))
        .toList();
  }

  Future<List<ChatMessage>> getMessagesAfter(String groupId, String afterId) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/groups/$groupId/messages',
      queryParameters: {'after': afterId},
    );
    final items = response['items'] as List<dynamic>? ?? [];
    return items
        .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>, groupId))
        .toList();
  }

  Future<int> sendReadReceipt(String groupId, String lastReadMessageId) async {
    final response = await _client.put<Map<String, dynamic>>(
      '/groups/$groupId/messages/read',
      data: {'last_read_message_id': lastReadMessageId},
    );
    return response['read_count'] as int? ?? 0;
  }

  Future<Map<String, int>> getReadCounts(String groupId) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/groups/$groupId/messages/read-counts',
    );
    final receipts = response['receipts'] as Map<String, dynamic>? ?? {};
    return receipts.map((key, value) => MapEntry(key, value as int? ?? 0));
  }
}
