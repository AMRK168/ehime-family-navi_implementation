/// 通知頻度（拡張版）
/// weekly: 毎週、biweekly: 隔週、monthly: 月1回
enum NotificationFrequencyV2 {
  weekly,   // 毎週
  biweekly, // 隔週
  monthly,  // 月1回
}

/// 通知時間帯
/// morning: 朝（9:00）、afternoon: 昼（12:00）、evening: 夕方（17:00）
enum NotificationTimeSlot {
  morning,   // 朝（9:00）
  afternoon, // 昼（12:00）
  evening,   // 夕方（17:00）
}

/// 通知設定モデル
/// ユーザーが通知を受け取る頻度・曜日・時間帯を管理するイミュータブルデータクラス。
class NotificationSettings {
  /// 通知頻度
  final NotificationFrequencyV2 frequency;

  /// 通知する曜日（1=月曜〜7=日曜）
  final int dayOfWeek;

  /// 通知時間帯
  final NotificationTimeSlot timeSlot;

  /// デフォルト: 毎週金曜の夕方
  const NotificationSettings({
    this.frequency = NotificationFrequencyV2.weekly,
    this.dayOfWeek = 5, // 金曜日
    this.timeSlot = NotificationTimeSlot.evening,
  });

  /// フィールドを部分更新した新しいインスタンスを返す
  NotificationSettings copyWith({
    NotificationFrequencyV2? frequency,
    int? dayOfWeek,
    NotificationTimeSlot? timeSlot,
  }) {
    return NotificationSettings(
      frequency: frequency ?? this.frequency,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      timeSlot: timeSlot ?? this.timeSlot,
    );
  }

  /// JSON形式にシリアライズする
  /// enum名をString化、dayOfWeekはintで保存
  Map<String, dynamic> toJson() => {
    'frequency': frequency.name,
    'dayOfWeek': dayOfWeek,
    'timeSlot': timeSlot.name,
  };

  /// JSONからデシリアライズする
  /// 不正値の場合はデフォルト値にフォールバック
  factory NotificationSettings.fromJson(Map<String, dynamic> json) {
    return NotificationSettings(
      frequency: NotificationFrequencyV2.values.byName(
        json['frequency'] as String? ?? 'weekly',
      ),
      dayOfWeek: json['dayOfWeek'] as int? ?? 5,
      timeSlot: NotificationTimeSlot.values.byName(
        json['timeSlot'] as String? ?? 'evening',
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NotificationSettings &&
        other.frequency == frequency &&
        other.dayOfWeek == dayOfWeek &&
        other.timeSlot == timeSlot;
  }

  @override
  int get hashCode => Object.hash(frequency, dayOfWeek, timeSlot);

  @override
  String toString() =>
      'NotificationSettings(frequency: $frequency, dayOfWeek: $dayOfWeek, timeSlot: $timeSlot)';
}
