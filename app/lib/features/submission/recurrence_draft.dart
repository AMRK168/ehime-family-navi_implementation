import '../../core/util/open_days.dart';
import '../../models/event_recurrence.dart';

/// 開催日の決め方の入力途中の値(申請フォームと日程の変更で共用)。
///
/// 決め方を切り替えても、曜日・第n週・選んだ日付の入力は残す(毎週 → 隔週 で選び直さなくてよい)。
class RecurrenceDraft {
  const RecurrenceDraft({
    this.type = RecurrenceType.daily,
    this.weekdays = const {},
    this.weeks = const {},
    this.dates = const [],
  });

  final RecurrenceType type;

  /// 曜日キー(`sun`〜`sat`)。毎週・隔週・毎月で使う。
  final Set<String> weekdays;

  /// 第n週(1〜5)。毎月で使う。
  final Set<int> weeks;

  /// 選んだ日付(ローカル日付・昇順)。日付を選ぶで使う。
  final List<DateTime> dates;

  /// 今の決まりから作る。null(AI収集・古い掲載)は期間中毎日。
  factory RecurrenceDraft.fromRecurrence(EventRecurrence? r) => r == null
      ? const RecurrenceDraft()
      : RecurrenceDraft(
          type: r.type,
          weekdays: r.weekdays.toSet(),
          weeks: r.weeks.toSet(),
          dates: (r.dates.map(dayOf).toList()..sort()),
        );

  RecurrenceDraft copyWith({
    RecurrenceType? type,
    Set<String>? weekdays,
    Set<int>? weeks,
    List<DateTime>? dates,
  }) => RecurrenceDraft(
    type: type ?? this.type,
    weekdays: weekdays ?? this.weekdays,
    weeks: weeks ?? this.weeks,
    dates: dates ?? this.dates,
  );

  /// 開催期間の外の日付を外す(期間を変えたとき)。外すものが無ければ自分を返す。
  RecurrenceDraft withinPeriod(DateTime start, DateTime end) {
    final kept = [
      for (final d in dates)
        if (!d.isBefore(dayOf(start)) && !d.isAfter(dayOf(end))) d,
    ];
    return kept.length == dates.length ? this : copyWith(dates: kept);
  }

  /// 入力の検証。問題が無ければ null。
  String? validate() {
    switch (type) {
      case RecurrenceType.daily:
        return null;
      case RecurrenceType.weekly:
      case RecurrenceType.biweekly:
        return weekdays.isEmpty ? '曜日を1つ以上選んでください' : null;
      case RecurrenceType.monthly:
        if (weeks.isEmpty) return '第何週かを1つ以上選んでください';
        return weekdays.isEmpty ? '曜日を1つ以上選んでください' : null;
      case RecurrenceType.dates:
        return dates.isEmpty ? '開催日を1日以上追加してください' : null;
    }
  }

  /// API に送る形。
  EventRecurrence toRecurrence() => switch (type) {
    RecurrenceType.daily => const EventRecurrence.daily(),
    RecurrenceType.weekly => EventRecurrence.weekly(weekdays.toList()),
    RecurrenceType.biweekly => EventRecurrence.biweekly(weekdays.toList()),
    RecurrenceType.monthly => EventRecurrence.monthly(
      weeks: weeks.toList(),
      weekdays: weekdays.toList(),
    ),
    RecurrenceType.dates => EventRecurrence.dates(dates),
  };
}
