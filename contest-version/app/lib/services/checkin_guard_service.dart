/// チェックイン不正防止サービス
/// QRコードによる参加確認の不正利用を防止する。
class CheckinGuardService {
  // 同一イベント重複防止: ユーザーID × イベントID = 1回限り
  final Set<String> _checkinHistory = {};

  // 端末バインド: デバイスIDごとのチェックイン記録
  final Map<String, Set<String>> _deviceCheckins = {};

  // 異常検知: イベントごとの短時間チェックイン記録
  final Map<String, List<DateTime>> _recentCheckins = {};

  // 事業者ロール: 事業者アカウントのIDセット
  final Set<String> _businessAccountIds = {'biz_001', 'biz_002'};

  /// 異常検知の閾値: 5分間に10回以上で警告
  static const int _alertThreshold = 10;
  static const Duration _alertWindow = Duration(minutes: 5);

  /// チェックインを試行し、結果を返す
  /// 不正の場合はエラー理由を含むResultを返す
  CheckinResult attemptCheckin({
    required String userId,
    required String eventId,
    required String deviceId,
  }) {
    // 1. 事業者アカウント除外
    if (_businessAccountIds.contains(userId)) {
      return CheckinResult.rejected(
        reason: '事業者アカウントではチェックインできません',
        type: CheckinRejectType.businessAccount,
      );
    }

    // 2. 同一イベント重複防止
    final checkinKey = '${userId}_$eventId';
    if (_checkinHistory.contains(checkinKey)) {
      return CheckinResult.rejected(
        reason: 'このイベントには既にチェックイン済みです',
        type: CheckinRejectType.duplicate,
      );
    }

    // 3. 端末バインドチェック
    final deviceUsers = _deviceCheckins[deviceId] ?? {};
    if (deviceUsers.isNotEmpty && !deviceUsers.contains(userId)) {
      // 同一端末から異なるアカウントでのチェックインを検知
      return CheckinResult.rejected(
        reason: '別のアカウントでこの端末からチェックイン済みです',
        type: CheckinRejectType.deviceBound,
      );
    }

    // 4. 異常検知チェック
    final now = DateTime.now();
    final recentList = _recentCheckins[eventId] ?? [];
    recentList.removeWhere((t) => now.difference(t) > _alertWindow);
    if (recentList.length >= _alertThreshold) {
      // 異常検知アラート（プロトタイプではログ出力）
      _triggerAlert(eventId, recentList.length);
      // アラートは出すがチェックイン自体はブロックしない（管理者判断用）
    }

    // チェックイン成功: 記録
    _checkinHistory.add(checkinKey);
    _deviceCheckins.putIfAbsent(deviceId, () => {}).add(userId);
    recentList.add(now);
    _recentCheckins[eventId] = recentList;

    return CheckinResult.success(
      message: 'チェックイン完了',
      isAlertTriggered: recentList.length >= _alertThreshold,
    );
  }

  /// チェックイン済みか確認
  bool hasCheckedIn(String userId, String eventId) {
    return _checkinHistory.contains('${userId}_$eventId');
  }

  /// 事業者アカウントか判定
  bool isBusinessAccount(String userId) {
    return _businessAccountIds.contains(userId);
  }

  /// 異常検知アラート発火（プロトタイプ: ログのみ）
  void _triggerAlert(String eventId, int count) {
    // TODO: 管理者に通知送信（プッシュ通知/メール等）
    // ignore: avoid_print
    print('[異常検知アラート] イベント $eventId: ${_alertWindow.inMinutes}分間に$count件のチェックイン');
  }

  /// デバッグ用: 履歴クリア
  void clearHistory() {
    _checkinHistory.clear();
    _deviceCheckins.clear();
    _recentCheckins.clear();
  }
}

/// チェックイン結果
class CheckinResult {
  final bool isSuccess;
  final String message;
  final CheckinRejectType? rejectType;
  final bool isAlertTriggered;

  const CheckinResult._({
    required this.isSuccess,
    required this.message,
    this.rejectType,
    this.isAlertTriggered = false,
  });

  factory CheckinResult.success({
    required String message,
    bool isAlertTriggered = false,
  }) {
    return CheckinResult._(
      isSuccess: true,
      message: message,
      isAlertTriggered: isAlertTriggered,
    );
  }

  factory CheckinResult.rejected({
    required String reason,
    required CheckinRejectType type,
  }) {
    return CheckinResult._(
      isSuccess: false,
      message: reason,
      rejectType: type,
    );
  }
}

/// チェックイン拒否理由
enum CheckinRejectType {
  /// 同一イベント重複
  duplicate,

  /// 事業者アカウント
  businessAccount,

  /// 端末バインド違反
  deviceBound,
}
