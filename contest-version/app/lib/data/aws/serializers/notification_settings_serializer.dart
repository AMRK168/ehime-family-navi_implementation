import '../../../domain/models/notification_settings.dart';

/// NotificationSettings の JSON シリアライザ
/// snake_case ↔ camelCase 変換を行う AWS API 向けシリアライザ
class NotificationSettingsSerializer {
  static NotificationSettings fromJson(Map<String, dynamic> json) {
    return NotificationSettings(
      frequency: NotificationFrequencyV2.values.byName(
        json['frequency'] as String? ?? 'weekly',
      ),
      dayOfWeek: json['day_of_week'] as int? ?? 5,
      timeSlot: NotificationTimeSlot.values.byName(
        json['time_slot'] as String? ?? 'evening',
      ),
    );
  }

  static Map<String, dynamic> toJson(NotificationSettings settings) {
    return {
      'frequency': settings.frequency.name,
      'day_of_week': settings.dayOfWeek,
      'time_slot': settings.timeSlot.name,
    };
  }
}
