import '../../domain/models/checkin_record.dart';
import '../../domain/models/checkin_result.dart';
import '../../domain/repositories/checkin_service.dart';
import 'api_client.dart';
import 'serializers/checkin_record_serializer.dart';
import 'serializers/checkin_result_serializer.dart';

/// チェックインサービスのAWS実装
///
/// API Gateway + Lambda経由でサーバーサイドのチェックイン処理を実行する。
/// サーバー側で以下を担当:
/// - Daily Token検証（当日UTC一致チェック）
/// - 重複チェックイン防止（同一ユーザー/イベント/日）
/// - ポイント付与
/// - CheckinRecord永続化（RDS PostgreSQL）
///
/// Requirements: 6.1, 6.2, 6.3, 6.4, 6.5, 6.6, 6.7
class AwsCheckinService implements CheckinService {
  final ApiClient _client;

  /// デフォルトのページサイズ（最大50件）
  static const int defaultPageSize = 50;

  /// チェックインリクエストのタイムアウト（QRスキャン後10秒以内）
  static const Duration checkinTimeout = Duration(seconds: 10);

  AwsCheckinService(this._client);

  /// チェックイン実行
  ///
  /// QRスキャン後10秒以内にcheckinリクエストを送信する。
  /// サーバー側で以下を検証・実行:
  /// - Daily Token検証（当日UTC一致チェック） [Req 6.2, 6.3]
  /// - 重複チェックイン防止 [Req 6.5]
  /// - CheckinRecord作成 + ポイント付与 [Req 6.4]
  /// - DB書き込み失敗時はポイント未付与 [Req 6.7]
  ///
  /// [userId] チェックインするユーザーのID
  /// [eventId] チェックイン対象イベントのID
  /// [timestamp] チェックイン実行日時（QRスキャン時刻）
  @override
  Future<CheckinResult> performCheckin({
    required String userId,
    required String eventId,
    required DateTime timestamp,
  }) async {
    try {
      final result = await _client.post<CheckinResult>(
        '/checkin',
        data: {
          'user_id': userId,
          'event_id': eventId,
          'timestamp': timestamp.toUtc().toIso8601String(),
        },
        fromJson: (json) => CheckinResultSerializer.fromJson(json),
      );
      return result;
    } on ApiException catch (e) {
      // サーバーからのエラーレスポンスをCheckinResultに変換
      return _mapApiExceptionToResult(e);
    }
  }

  /// ユーザーの特定イベントへのチェックイン済み判定
  ///
  /// サーバーに問い合わせて、指定ユーザーが指定イベントに
  /// 当日チェックイン済みかどうかを確認する。
  @override
  Future<bool> isCheckedIn({
    required String userId,
    required String eventId,
  }) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/checkin/status',
        queryParameters: {
          'user_id': userId,
          'event_id': eventId,
        },
      );
      return response['is_checked_in'] as bool? ?? false;
    } on ApiException {
      // エラー時はチェックイン未済として扱う（安全側に倒す）
      return false;
    }
  }

  /// ユーザーのチェックイン履歴取得（日時降順）
  ///
  /// 最大50件/リクエスト、ページネーション対応 [Req 6.6]
  /// [userId] 履歴を取得するユーザーのID
  @override
  Future<List<CheckinRecord>> getCheckinHistory(String userId) async {
    return getCheckinHistoryPaginated(userId: userId, page: 1);
  }

  /// ページネーション対応のチェックイン履歴取得
  ///
  /// 降順（最新順）で最大50件/ページのレコードを返す [Req 6.6]
  /// [userId] 履歴を取得するユーザーのID
  /// [page] ページ番号（1始まり）
  Future<List<CheckinRecord>> getCheckinHistoryPaginated({
    required String userId,
    int page = 1,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/checkin/history',
      queryParameters: {
        'user_id': userId,
        'page': page,
        'per_page': defaultPageSize,
      },
    );

    final items = response['items'] as List<dynamic>?;
    if (items == null || items.isEmpty) {
      return [];
    }

    return items
        .map((item) =>
            CheckinRecordSerializer.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  /// ApiExceptionをCheckinResultに変換する
  ///
  /// サーバーが返すエラーコードに基づいて適切なCheckinResult型を返す。
  CheckinResult _mapApiExceptionToResult(ApiException e) {
    switch (e.errorCode) {
      case 'CHECKIN_DUPLICATE':
        // 重複チェックイン [Req 6.5]
        return CheckinDuplicateError(
          firstCheckinAt: DateTime.now(),
        );
      case 'CHECKIN_INVALID_TOKEN':
      case 'CHECKIN_EXPIRED_TOKEN':
        // トークン検証失敗 [Req 6.3]
        return CheckinTimeWindowError(
          eventStart: DateTime.now(),
          eventEnd: DateTime.now(),
        );
      case 'CHECKIN_LOCATION_INVALID':
        return const CheckinLocationError();
      case 'SYSTEM_INTERNAL_ERROR':
        // DB書き込み失敗等 [Req 6.7]
        return CheckinSystemError(message: e.message);
      default:
        return CheckinSystemError(message: e.message);
    }
  }
}
