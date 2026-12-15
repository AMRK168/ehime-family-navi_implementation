import '../core/util/date_codec.dart';
import 'event_schedule.dart';

// 開催日の決め方(business_listing_spec_v2.md 3.5。backend/src/core/recurrence.ts と同じ形)。

/// `recurrence.type`。
enum RecurrenceType { daily, weekly, biweekly, monthly, dates }

/// 開催日の決め方。期間中毎日 / 毎週 / 隔週(開始日の週から2週ごと)/ 毎月 第n曜日 / 日付を選ぶ。
/// API の `recurrence: null`(AI収集・古い掲載)は期間中毎日として扱う。
class EventRecurrence {
  const EventRecurrence.daily()
    : type = RecurrenceType.daily,
      weekdays = const [],
      weeks = const [],
      dates = const [];

  const EventRecurrence.weekly(this.weekdays)
    : type = RecurrenceType.weekly,
      weeks = const [],
      dates = const [];

  /// 開始日の週(月曜はじまり)から2週ごと。
  const EventRecurrence.biweekly(this.weekdays)
    : type = RecurrenceType.biweekly,
      weeks = const [],
      dates = const [];

  /// 毎月の第n(1〜5)の曜日。
  const EventRecurrence.monthly({required this.weeks, required this.weekdays})
    : type = RecurrenceType.monthly,
      dates = const [];

  /// 選んだ日付(ローカル日付の0時)。
  const EventRecurrence.dates(this.dates)
    : type = RecurrenceType.dates,
      weekdays = const [],
      weeks = const [];

  final RecurrenceType type;

  /// 曜日キー([EventHours.weekdayKeys])。weekly / biweekly / monthly のみ。
  final List<String> weekdays;

  /// 第n週(1〜5)。monthly のみ。
  final List<int> weeks;
  final List<DateTime> dates;

  bool get isDaily => type == RecurrenceType.daily;

  /// API の値を読む。null・不正な値は null(期間中毎日として扱う)。
  static EventRecurrence? fromJson(Object? json) {
    if (json is! Map) return null;
    final weekdays = [
      for (final d in (json['weekdays'] is List ? json['weekdays'] as List : const []))
        if (d is String && EventHours.weekdayKeys.contains(d)) d,
    ];
    switch (json['type']) {
      case 'daily':
        return const EventRecurrence.daily();
      case 'weekly':
        return EventRecurrence.weekly(weekdays);
      case 'biweekly':
        return EventRecurrence.biweekly(weekdays);
      case 'monthly':
        return EventRecurrence.monthly(
          weeks: [
            for (final w in (json['weeks'] is List ? json['weeks'] as List : const []))
              if (w is int && w >= 1 && w <= 5) w,
          ],
          weekdays: weekdays,
        );
      case 'dates':
        return EventRecurrence.dates([
          for (final d in (json['dates'] is List ? json['dates'] as List : const []))
            ?parseDateTime(d),
        ]);
      default:
        return null;
    }
  }

  /// API に送る形。曜日は日曜はじまりの順、週・日付は昇順にし、重複を除く。
  Map<String, dynamic> toJson() {
    final days = [
      for (final key in EventHours.weekdayKeys)
        if (weekdays.contains(key)) key,
    ];
    return switch (type) {
      RecurrenceType.daily => {'type': 'daily'},
      RecurrenceType.weekly => {'type': 'weekly', 'weekdays': days},
      RecurrenceType.biweekly => {'type': 'biweekly', 'weekdays': days},
      RecurrenceType.monthly => {
        'type': 'monthly',
        'weeks': weeks.toSet().toList()..sort(),
        'weekdays': days,
      },
      RecurrenceType.dates => {
        'type': 'dates',
        'dates': dates.map(formatYmd).toSet().toList()..sort(),
      },
    };
  }

  @override
  bool operator ==(Object other) =>
      other is EventRecurrence &&
      other.toJson().toString() == toJson().toString();

  @override
  int get hashCode => toJson().toString().hashCode;
}

/// `土・日`(月曜はじまりの順)。
String _weekdaysLabel(List<String> keys) => [
  for (final key in EventHours.displayOrder)
    if (keys.contains(key)) EventHours.weekdayLabels[key],
].join('・');

/// 「期間中毎日」「毎週土・日曜」「隔週土曜」「毎月第2・第4土曜」「指定日(3日)」。
/// backend の recurrenceLabel と同じ文。
String recurrenceLabel(EventRecurrence? r) {
  if (r == null) return '期間中毎日';
  switch (r.type) {
    case RecurrenceType.daily:
      return '期間中毎日';
    case RecurrenceType.weekly:
      return '毎週${_weekdaysLabel(r.weekdays)}曜';
    case RecurrenceType.biweekly:
      return '隔週${_weekdaysLabel(r.weekdays)}曜';
    case RecurrenceType.monthly:
      final weeks = (r.weeks.toSet().toList()..sort()).map((w) => '第$w');
      return '毎月${weeks.join('・')}${_weekdaysLabel(r.weekdays)}曜';
    case RecurrenceType.dates:
      return '指定日(${r.dates.map(formatYmd).toSet().length}日)';
  }
}
