// 開催日の決め方を実際の開催日に展開する(backend/src/core/recurrence.ts の matchesRecurrence /
// expandOpenDates と同じ規則)。申請フォーム・日程の変更で、保存前に開催日を見せるのに使う。
// 保存後の掲載はサーバーが展開した Event.openDates を使う(open_days.dart)。

import '../../models/event_recurrence.dart';
import '../../models/event_schedule.dart';
import 'date_codec.dart';
import 'open_days.dart';

/// 開催日の一覧の上限(backend の MAX_OPEN_DATES と同じ)。
const int kMaxOpenDates = 120;

/// a から b までの日数(b - a)。夏時間の影響を受けないよう UTC で数える。
int _daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;

/// その週(月曜はじまり)の月曜日。
DateTime _mondayOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));

/// 決まりに合う日か(期間・時間・お休みは見ない)。[start] は開催期間の開始日(隔週の基準)。
bool matchesRecurrence(EventRecurrence r, DateTime date, DateTime start) {
  final day = dayOf(date);
  final weekday = EventHours.weekdayKeyOf(day);
  switch (r.type) {
    case RecurrenceType.daily:
      return true;
    case RecurrenceType.weekly:
      return r.weekdays.contains(weekday);
    case RecurrenceType.biweekly:
      final weeks = (_daysBetween(_mondayOf(dayOf(start)), day) / 7).floor();
      return r.weekdays.contains(weekday) && weeks % 2 == 0;
    case RecurrenceType.monthly:
      return r.weekdays.contains(weekday) && r.weeks.contains((day.day / 7).ceil());
    case RecurrenceType.dates:
      return r.dates.any((d) => isSameDay(dayOf(d), day));
  }
}

/// 実際の開催日の一覧: 期間内で、決まりに合い、(曜日ごとの時間なら)その曜日に時間があり、お休みでない日。
/// 最大 [kMaxOpenDates] 件。[recurrence] が null なら期間中毎日。
List<DateTime> expandOpenDates({
  required DateTime start,
  required DateTime end,
  EventRecurrence? recurrence,
  EventHours hours = const EventHours.unknown(),
  List<DateTime> closedDates = const [],
}) {
  final first = dayOf(start);
  final last = dayOf(end);
  final closed = {for (final c in closedDates) formatYmd(dayOf(c))};
  final out = <DateTime>[];
  for (
    var d = first;
    !d.isAfter(last) && out.length < kMaxOpenDates;
    d = DateTime(d.year, d.month, d.day + 1)
  ) {
    if (closed.contains(formatYmd(d))) continue;
    if (recurrence != null && !matchesRecurrence(recurrence, d, first)) {
      continue;
    }
    if (hours.mode == HoursMode.weekly &&
        (hours.days[EventHours.weekdayKeyOf(d)] ?? const []).isEmpty) {
      continue;
    }
    out.add(d);
  }
  return out;
}
