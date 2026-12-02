import '../../domain/models/notification_settings.dart';
import 'api_client.dart';
import 'serializers/notification_settings_serializer.dart';

/// デバイストークン登録結果
class DeviceRegistrationResult {
  /// 登録成功かどうか
  final bool success;

  /// SNSのエンドポイントARN（登録成功時）
  final String? endpointArn;

  /// エラーメッセージ（失敗時）
  final String? errorMessage;

  const DeviceRegistrationResult({
    required this.success,
    this.endpointArn,
    this.errorMessage,
  });
}

/// 通知スケジュール結果
class NotificationScheduleResult {
  /// スケジュール成功かどうか
  final bool success;

  /// スケジュールID（成功時）
  final String? scheduleId;

  /// 次回配信予定時刻（成功時）
  final DateTime? nextDeliveryAt;

  /// エラーメッセージ（失敗時）
  final String? errorMessage;

  const NotificationScheduleResult({
    required this.success,
    this.scheduleId,
    this.nextDeliveryAt,
    this.errorMessage,
  });
}

/// プッシュ通知サービスのAWS実装（SNS連携）
///
/// API Gateway + Lambda経由でサーバーサイドの通知管理を実行する。
/// クライアント側はスケジューリングリクエストを送信するのみで、
/// 実際の配信制御（スケジュール制約、頻度制限、リトライ）はサーバー側が担当する。
///
/// サーバー側で以下を担当:
/// - デバイストークンのSNSプラットフォームエンドポイント登録
/// - dayOfWeek + timeSlot制約に基づく配信スケジューリング
/// - 頻度制限（1回/3回/7回 per week）
/// - リマインダー通知（1日前/3日前、次のtimeSlotで配信）
/// - 無効トークン検出→登録解除（1分以内）
/// - 配信失敗リトライ（3回、指数バックオフ30秒起点）
///
/// Requirements: 13.1, 13.2, 13.3, 13.4, 13.5, 13.6, 13.7
class AwsNotificationService {
  final ApiClient _client;

  /// デバイストークン登録のタイムアウト（5秒以内） [Req 13.1]
  static const Duration registerTimeout = Duration(seconds: 5);

  AwsNotificationService(this._client);

  /// デバイストークンをSNSに登録する
  ///
  /// POST /notifications/register
  /// サーバー側でSNSプラットフォームエンドポイントを作成し、
  /// デバイストークンを関連付ける。5秒以内に完了する。[Req 13.1]
  ///
  /// [deviceToken] FCM/APNsから取得したデバイストークン
  /// [platform] プラットフォーム識別子（'android' or 'ios'）
  /// [userId] 登録するユーザーのID
  ///
  /// サーバー側で自動的に:
  /// - 無効トークン検出時に登録解除（1分以内） [Req 13.6]
  Future<DeviceRegistrationResult> registerDevice({
    required String deviceToken,
    required String platform,
    required String userId,
  }) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        '/notifications/register',
        data: {
          'device_token': deviceToken,
          'platform': platform,
          'user_id': userId,
        },
        fromJson: (json) => json,
      );

      return DeviceRegistrationResult(
        success: true,
        endpointArn: response['endpoint_arn'] as String?,
      );
    } on ApiException catch (e) {
      return DeviceRegistrationResult(
        success: false,
        errorMessage: e.message,
      );
    }
  }

  /// デバイストークンの登録を解除する
  ///
  /// DELETE /notifications/register
  /// SNSプラットフォームエンドポイントを削除し、
  /// 以降の通知配信を停止する。
  ///
  /// [deviceToken] 解除するデバイストークン
  /// [userId] 解除するユーザーのID
  Future<bool> unregisterDevice({
    required String deviceToken,
    required String userId,
  }) async {
    try {
      await _client.delete<Map<String, dynamic>>(
        '/notifications/register',
        data: {
          'device_token': deviceToken,
          'user_id': userId,
        },
        fromJson: (json) => json,
      );
      return true;
    } on ApiException {
      return false;
    }
  }

  /// おすすめ通知のスケジュールを設定する
  ///
  /// POST /notifications/schedule-recommendation
  /// サーバー側でユーザーのNotificationSettingsに基づいて配信を制御する:
  /// - dayOfWeek + timeSlot内のみ配信 [Req 13.2]
  /// - 頻度制限（weekly=1回, biweekly≒3回, monthly≒7回/week） [Req 13.5]
  /// - 現在時刻が設定外の場合、次のマッチングウィンドウまでキュー [Req 13.2]
  ///
  /// [userId] 通知対象ユーザーのID
  /// [settings] ユーザーの通知設定（dayOfWeek、timeSlot、frequency）
  Future<NotificationScheduleResult> scheduleRecommendation({
    required String userId,
    required NotificationSettings settings,
  }) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        '/notifications/schedule-recommendation',
        data: {
          'user_id': userId,
          'settings': NotificationSettingsSerializer.toJson(settings),
        },
        fromJson: (json) => json,
      );

      return NotificationScheduleResult(
        success: true,
        scheduleId: response['schedule_id'] as String?,
        nextDeliveryAt: response['next_delivery_at'] != null
            ? DateTime.parse(response['next_delivery_at'] as String)
            : null,
      );
    } on ApiException catch (e) {
      return NotificationScheduleResult(
        success: false,
        errorMessage: e.message,
      );
    }
  }

  /// イベントリマインダー通知をスケジュールする
  ///
  /// POST /notifications/schedule-reminder
  /// サーバー側で以下を制御:
  /// - 1日前 or 3日前にリマインダーを送信 [Req 13.3]
  /// - ユーザーの設定timeSlotの開始時刻に配信 [Req 13.3]
  /// - 予約がリマインダー期間内の場合、次の利用可能なtimeSlotで配信 [Req 13.4]
  /// - 配信失敗時は3回リトライ（指数バックオフ、30秒起点） [Req 13.7]
  ///
  /// [userId] 通知対象ユーザーのID
  /// [eventId] リマインダー対象のイベントID
  /// [eventDate] イベント開催日時
  /// [reminderDaysBefore] リマインダー送信日数（1 or 3）
  Future<NotificationScheduleResult> scheduleReminder({
    required String userId,
    required String eventId,
    required DateTime eventDate,
    int reminderDaysBefore = 1,
  }) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        '/notifications/schedule-reminder',
        data: {
          'user_id': userId,
          'event_id': eventId,
          'event_date': eventDate.toUtc().toIso8601String(),
          'reminder_days_before': reminderDaysBefore,
        },
        fromJson: (json) => json,
      );

      return NotificationScheduleResult(
        success: true,
        scheduleId: response['schedule_id'] as String?,
        nextDeliveryAt: response['next_delivery_at'] != null
            ? DateTime.parse(response['next_delivery_at'] as String)
            : null,
      );
    } on ApiException catch (e) {
      return NotificationScheduleResult(
        success: false,
        errorMessage: e.message,
      );
    }
  }

  /// ユーザーの通知設定を更新する
  ///
  /// PUT /notifications/settings
  /// サーバー側に通知設定を保存し、既存のスケジュールを
  /// 新しい設定に合わせて調整する。
  ///
  /// [userId] 設定を更新するユーザーのID
  /// [settings] 新しい通知設定
  Future<bool> updateNotificationSettings({
    required String userId,
    required NotificationSettings settings,
  }) async {
    try {
      await _client.put<Map<String, dynamic>>(
        '/notifications/settings',
        data: {
          'user_id': userId,
          'settings': NotificationSettingsSerializer.toJson(settings),
        },
        fromJson: (json) => json,
      );
      return true;
    } on ApiException {
      return false;
    }
  }

  /// ユーザーの通知設定を取得する
  ///
  /// GET /notifications/settings
  /// サーバーから現在の通知設定を取得する。
  ///
  /// [userId] 設定を取得するユーザーのID
  Future<NotificationSettings> getNotificationSettings({
    required String userId,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/notifications/settings',
      queryParameters: {'user_id': userId},
      fromJson: (json) => json,
    );

    final settingsJson = response['settings'] as Map<String, dynamic>?;
    if (settingsJson != null) {
      return NotificationSettingsSerializer.fromJson(settingsJson);
    }
    return const NotificationSettings();
  }

  /// スケジュール済み通知を取り消す
  ///
  /// DELETE /notifications/schedule/{scheduleId}
  /// 既にスケジュールされたリマインダーやおすすめ通知をキャンセルする。
  ///
  /// [scheduleId] 取り消すスケジュールのID
  Future<bool> cancelScheduledNotification({
    required String scheduleId,
  }) async {
    try {
      await _client.delete<Map<String, dynamic>>(
        '/notifications/schedule/$scheduleId',
        fromJson: (json) => json,
      );
      return true;
    } on ApiException {
      return false;
    }
  }

  /// ユーザーの通知履歴を取得する
  ///
  /// GET /notifications/history
  /// 配信済み通知の履歴を取得する（ページネーション対応）。
  ///
  /// [userId] 履歴を取得するユーザーのID
  /// [page] ページ番号（1始まり）
  /// [perPage] 1ページあたりの件数（デフォルト20）
  Future<List<NotificationHistoryItem>> getNotificationHistory({
    required String userId,
    int page = 1,
    int perPage = 20,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/notifications/history',
      queryParameters: {
        'user_id': userId,
        'page': page,
        'per_page': perPage,
      },
      fromJson: (json) => json,
    );

    final items = response['items'] as List<dynamic>? ?? [];
    return items
        .map((item) => NotificationHistoryItem.fromJson(
            item as Map<String, dynamic>))
        .toList();
  }
}

/// 通知履歴アイテム
class NotificationHistoryItem {
  /// 通知ID
  final String id;

  /// 通知タイプ（'recommendation', 'reminder'）
  final String type;

  /// 通知タイトル
  final String title;

  /// 通知本文
  final String body;

  /// 配信ステータス（'delivered', 'failed', 'pending'）
  final String status;

  /// 配信日時
  final DateTime? deliveredAt;

  /// 作成日時
  final DateTime createdAt;

  const NotificationHistoryItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.status,
    this.deliveredAt,
    required this.createdAt,
  });

  factory NotificationHistoryItem.fromJson(Map<String, dynamic> json) {
    return NotificationHistoryItem(
      id: json['id'] as String,
      type: json['type'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      status: json['status'] as String,
      deliveredAt: json['delivered_at'] != null
          ? DateTime.parse(json['delivered_at'] as String)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'body': body,
        'status': status,
        'delivered_at': deliveredAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}
