import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../core/api/api_response.dart';
import '../models/thread.dart';

/// 運営とのやりとり API(operator_console_spec_v2.md 1.6)。
/// 見られるのは申請したゲストと、承認したイベントの事業者のメンバーだけ(サーバーがゲスト ID で判定)。
/// 見られないスレッドは存在しない場合と同じ `404 NOT_FOUND`。
class ThreadRepository {
  const ThreadRepository(this._dio);

  final Dio _dio;

  static String _messages(String threadId) =>
      '/threads/${Uri.encodeComponent(threadId)}/messages';

  /// `GET /me/threads`。自分が見られるスレッド(新しい順)。本文は含まない。
  Future<List<ThreadSummary>> list() => guardApi(() async {
    final res = await _dio.get<dynamic>('/me/threads');
    return res.dataList.map(ThreadSummary.fromJson).toList();
  });

  /// `GET /threads/{threadId}/messages`。古い順。
  Future<List<ThreadMessage>> messages(String threadId) => guardApi(() async {
    final res = await _dio.get<dynamic>(_messages(threadId));
    return res.dataList.map(ThreadMessage.fromJson).toList();
  });

  /// `POST /threads/{threadId}/messages`。[body] は1〜1000字。
  /// 空・長すぎは `400`、1日30件を超えると `429 RATE_LIMITED`(サーバーの文言)。
  Future<ThreadMessage> send(String threadId, String body) =>
      guardApi(() async {
        final res = await _dio.post<dynamic>(
          _messages(threadId),
          data: {'body': body},
        );
        return ThreadMessage.fromJson(res.dataMap);
      });
}
