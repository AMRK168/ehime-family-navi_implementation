// 開催日の判定(business_listing_spec_v2.md 3.2。backend/src/core/schedule.ts の isOpenDay / nextOpenDay と同じ規則)。
// 日付はすべて端末のローカル日付で扱う。予約・一覧カード・掲載管理はここだけを使う。

import '../../models/event.dart';

/// 年月日だけにする(時刻つき UTC の古いデータはローカルに直してから)。
DateTime dayOf(DateTime d) {
  final local = d.isUtc ? d.toLocal() : d;
  return DateTime(local.year, local.month, local.day);
}

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// 開催期間(ローカル日付)。開始日が無ければ null。終了日が無い・開始より前なら開始日と同じ。
({DateTime start, DateTime end})? eventSpanOf(Event event) {
  final startRaw = event.startDate;
  if (startRaw == null) return null;
  final start = dayOf(startRaw);
  final endRaw = event.endDate;
  final end = endRaw == null ? start : dayOf(endRaw);
  return (start: start, end: end.isBefore(start) ? start : end);
}

/// 開催日か: 期間内、(曜日ごとなら)その曜日に時間帯がある、お休みの日でない。
bool isOpenOn(Event event, DateTime date) {
  final span = eventSpanOf(event);
  if (span == null) return false;
  final day = dayOf(date);
  if (day.isBefore(span.start) || day.isAfter(span.end)) return false;
  if (event.closedDates.any((c) => isSameDay(dayOf(c), day))) return false;
  final slots = event.hours.slotsOn(day);
  return slots == null || slots.isNotEmpty;
}

/// [from] 以降([from] を含む)で最初の開催日。[until](既定は終了日)までに無ければ null。
DateTime? nextOpenDay(Event event, DateTime from, {DateTime? until}) {
  final span = eventSpanOf(event);
  if (span == null) return null;
  final limitDay = until == null ? null : dayOf(until);
  final last = limitDay != null && limitDay.isBefore(span.end)
      ? limitDay
      : span.end;
  // 曜日のくり返しは7日で一巡するので、お休みの日の数 + 7日 を調べれば足りる。
  final tries = event.closedDates.length + 8;
  final fromDay = dayOf(from);
  var d = fromDay.isAfter(span.start) ? fromDay : span.start;
  for (var i = 0; !d.isAfter(last) && i < tries; i++) {
    if (isOpenOn(event, d)) return d;
    d = DateTime(d.year, d.month, d.day + 1);
  }
  return null;
}

/// 今日が開催期間内なのに開催日でない(一覧カードの「本日休み」)。
bool isClosedToday(Event event, DateTime now) {
  final span = eventSpanOf(event);
  if (span == null) return false;
  final today = dayOf(now);
  if (today.isBefore(span.start) || today.isAfter(span.end)) return false;
  return !isOpenOn(event, today);
}
