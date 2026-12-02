import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../domain/models/user_settings.dart';

/// 通知タイプ
enum AppNotificationType {
  eventReminder, // イベントリマインダー
  recommendation, // おすすめイベント
  newEvent, // 新着イベント
  pointEarned, // ポイント獲得
  groupMessage, // グループ新着メッセージ
  pollCreated, // 投票開始
  pollClosed, // 投票終了
  memberJoined, // メンバー参加
  eventShared, // イベント共有
}

/// 通知サービス
/// flutter_local_notificationsを使用したローカル通知管理。
/// アプリ通知（イベントリマインド、おすすめ、新着、ポイント）
/// グループ通知（メッセージ、投票、メンバー参加、共有）
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  /// 通知プラグインを初期化する
  static Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(initSettings);
    _initialized = true;
  }

  /// 通知が許可されている期間かどうかを判定
  /// 毎月10日〜24日のみ通知を送信する
  static bool isNotificationWindowOpen(DateTime date) {
    return date.day >= 10 && date.day <= 24;
  }

  /// AIおすすめ通知のスケジュール
  Future<void> scheduleRecommendationNotification({
    required NotificationFrequency frequency,
    required String eventTitle,
    required DateTime scheduledDate,
  }) async {
    if (frequency == NotificationFrequency.off) return;
    if (!isNotificationWindowOpen(scheduledDate)) return;
    await _showNotification(
      id: 'recommendation_${eventTitle.hashCode}'.hashCode,
      title: 'おすすめイベント',
      body: eventTitle,
      type: AppNotificationType.recommendation,
    );
  }

  /// リマインド通知をスケジュール（前日＋当日）
  Future<void> scheduleReminderNotifications({
    required String eventId,
    required String title,
    required DateTime eventDate,
  }) async {
    final dayBefore = DateTime(
        eventDate.year, eventDate.month, eventDate.day - 1, 18, 0);
    final dayOf = DateTime(
        eventDate.year, eventDate.month, eventDate.day, 9, 0);

    if (dayBefore.isAfter(DateTime.now())) {
      await _showNotification(
        id: eventId.hashCode,
        title: 'リマインド',
        body: '明日は $title です',
        type: AppNotificationType.eventReminder,
      );
    }

    if (dayOf.isAfter(DateTime.now())) {
      await _showNotification(
        id: eventId.hashCode + 1,
        title: '本日の予定',
        body: '今日は $title です',
        type: AppNotificationType.eventReminder,
      );
    }
  }

  // ─── グループ通知 ──────────────────────────────────────────

  /// グループ新着メッセージ通知
  Future<void> notifyGroupMessage({
    required String groupName,
    required String senderName,
    required String message,
  }) async {
    await _showNotification(
      id: DateTime.now().millisecondsSinceEpoch % 100000,
      title: groupName,
      body: '$senderName: $message',
      type: AppNotificationType.groupMessage,
    );
  }

  /// 投票開始/終了通知
  Future<void> notifyPollEvent({
    required String groupName,
    required String pollQuestion,
    required bool isStart,
  }) async {
    await _showNotification(
      id: DateTime.now().millisecondsSinceEpoch % 100000,
      title: isStart ? '新しい投票' : '投票が締め切られました',
      body: '$groupName: $pollQuestion',
      type: isStart ? AppNotificationType.pollCreated : AppNotificationType.pollClosed,
    );
  }

  /// メンバー参加通知
  Future<void> notifyMemberJoined({
    required String groupName,
    required String memberName,
  }) async {
    await _showNotification(
      id: DateTime.now().millisecondsSinceEpoch % 100000,
      title: groupName,
      body: '$memberName がグループに参加しました',
      type: AppNotificationType.memberJoined,
    );
  }

  /// イベント共有通知
  Future<void> notifyEventShared({
    required String groupName,
    required String sharedBy,
    required String eventTitle,
  }) async {
    await _showNotification(
      id: DateTime.now().millisecondsSinceEpoch % 100000,
      title: groupName,
      body: '$sharedBy が $eventTitle を共有しました',
      type: AppNotificationType.eventShared,
    );
  }

  // ─── アプリ通知 ──────────────────────────────────────────

  /// 新着イベント通知
  Future<void> notifyNewEvent({required String eventTitle}) async {
    await _showNotification(
      id: DateTime.now().millisecondsSinceEpoch % 100000,
      title: '新しいイベント',
      body: '新しいイベントが追加されました: $eventTitle',
      type: AppNotificationType.newEvent,
    );
  }

  /// ポイント獲得通知
  Future<void> notifyPointEarned({required int points}) async {
    await _showNotification(
      id: DateTime.now().millisecondsSinceEpoch % 100000,
      title: 'ポイント獲得',
      body: '${points}pt を獲得しました',
      type: AppNotificationType.pointEarned,
    );
  }

  // ─── 内部実装 ──────────────────────────────────────────────

  /// 通知を表示する（flutter_local_notifications使用）
  Future<void> _showNotification({
    required int id,
    required String title,
    required String body,
    required AppNotificationType type,
  }) async {
    if (!_initialized) {
      await initialize();
    }

    // チャンネル設定（通知タイプに応じて分ける）
    final channelId = _getChannelId(type);
    final channelName = _getChannelName(type);

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );

    final details = NotificationDetails(android: androidDetails);

    await _plugin.show(id, title, body, details);
  }

  /// 通知タイプに応じたチャンネルIDを返す
  String _getChannelId(AppNotificationType type) {
    switch (type) {
      case AppNotificationType.eventReminder:
      case AppNotificationType.recommendation:
      case AppNotificationType.newEvent:
      case AppNotificationType.pointEarned:
        return 'app_notifications';
      case AppNotificationType.groupMessage:
      case AppNotificationType.pollCreated:
      case AppNotificationType.pollClosed:
      case AppNotificationType.memberJoined:
      case AppNotificationType.eventShared:
        return 'group_notifications';
    }
  }

  /// 通知タイプに応じたチャンネル名を返す
  String _getChannelName(AppNotificationType type) {
    switch (type) {
      case AppNotificationType.eventReminder:
      case AppNotificationType.recommendation:
      case AppNotificationType.newEvent:
      case AppNotificationType.pointEarned:
        return 'アプリ通知';
      case AppNotificationType.groupMessage:
      case AppNotificationType.pollCreated:
      case AppNotificationType.pollClosed:
      case AppNotificationType.memberJoined:
      case AppNotificationType.eventShared:
        return 'グループ通知';
    }
  }
}
