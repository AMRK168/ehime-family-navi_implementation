import 'package:intl/intl.dart';

import '../../../core/util/open_days.dart';
import '../../../models/event.dart';
import '../../../models/event_recurrence.dart';
import 'date_format.dart';

// 開催日の決め方・次回の開催日の表示文(business_listing_spec_v2.md 3.5)。
//   日程   隔週土曜(2026年12月5日(土)〜2027年1月30日(土))
//          次回 12月20日(土)

/// 開催日のプレビュー([openDatesPreview])に並べる日数。
const int kPreviewDates = 3;

/// 次の開催日が無いときの文。
const String kNoUpcomingOpenDays = 'これからの開催日はありません';

/// `12月20日(土)`。
String formatOpenDay(DateTime d) =>
    DateFormat('M月d日(E)', 'ja_JP').format(dayOf(d));

/// `12/20(土)`(プレビュー用の短い形)。
String _shortDay(DateTime d) => DateFormat('M/d(E)', 'ja_JP').format(dayOf(d));

/// 申請フォーム・日程の変更での開催日のプレビュー。
/// `開催日: 12/5(土)、12/19(土)、1/2(土) ほか全8日`(3日以下なら `開催日: 12/5(土)、12/19(土)(全2日)`)。
String openDatesPreview(List<DateTime> dates) {
  final shown = dates.take(kPreviewDates).map(_shortDay).join('、');
  return dates.length > kPreviewDates
      ? '開催日: $shown ほか全${dates.length}日'
      : '開催日: $shown(全${dates.length}日)';
}

/// `次回 12月20日(土)`。今日([now])以降に開催日が無ければ [kNoUpcomingOpenDays]。
String nextOpenDayText(Event event, DateTime now) {
  final next = nextOpenDay(event, now);
  return next == null ? kNoUpcomingOpenDays : '次回 ${formatOpenDay(next)}';
}

/// 決まりがある掲載([hasRecurrenceRule])の短い説明: `隔週土曜(次回 12月20日(土))`。
/// 次の開催日が無ければ `隔週土曜(これからの開催日はありません)`。決まりが無ければ null。
String? recurrenceSummary(Event event, DateTime now) {
  if (!hasRecurrenceRule(event)) return null;
  return '${recurrenceLabel(event.recurrence)}(${nextOpenDayText(event, now)})';
}

/// 今日以降の開催日(お休みを除く)。
List<DateTime> upcomingOpenDays(Event event, DateTime now) {
  final today = dayOf(now);
  return [
    for (final d in (event.openDates ?? const <DateTime>[]).map(dayOf))
      if (!d.isBefore(today) && isOpenOn(event, d)) d,
  ];
}

/// 詳細の日程の行(値と補足)。決まりの無い掲載・1日だけの掲載は null(今までどおりの表示にする)。
///
/// - 日付を選ぶ・これからの開催日が6日以下: `12月6日(土)、12月20日(土)`
/// - それ以外: `隔週土曜(2026年12月5日(土)〜2027年1月30日(土))` と `次回 12月20日(土)`
({String value, String? note, bool noUpcoming})? recurringScheduleText(
  Event event,
  DateTime now, {
  required String period,
}) {
  final span = eventSpanOf(event);
  if (!hasRecurrenceRule(event) || span == null) return null;
  if (isSameDay(span.start, span.end)) return null;
  final upcoming = upcomingOpenDays(event, now);
  if (event.recurrence!.type == RecurrenceType.dates &&
      upcoming.isNotEmpty &&
      upcoming.length <= 6) {
    return (
      value: upcoming.map(formatOpenDay).join('、'),
      note: null,
      noUpcoming: false,
    );
  }
  final label = recurrenceLabel(event.recurrence);
  return (
    value: period == kNoValue ? label : '$label($period)',
    note: nextOpenDayText(event, now),
    noUpcoming: upcoming.isEmpty,
  );
}
