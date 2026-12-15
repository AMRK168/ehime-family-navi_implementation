// 開催日の判定(business_listing_spec_v2.md 3.2。backend/src/core/schedule.ts の isOpenDay / nextOpenDay と同じ規則)。
// 日付はすべて端末のローカル日付で扱う。予約・一覧カード・掲載管理はここだけを使う。
// 開催日の一覧(Event.openDates)がある掲載は、その一覧だけを見る(お休みの日は除く)。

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

/// 毎日ではない開催日の決め方(毎週・隔週・毎月・日付を選ぶ)を持ち、開催日の一覧がある掲載か。
/// 一覧カードはこの掲載に「次回」の日付を出し、「本日休み」は出さない。
bool hasRecurrenceRule(Event event) {
  final r = event.recurrence;
  return event.openDates != null && r != null && !r.isDaily;
}

bool _isClosedDate(Event event, DateTime day) =>
    event.closedDates.any((c) => isSameDay(dayOf(c), day));

/// 開催日か: 期間内、お休みの日でない、かつ
/// 開催日の一覧があればその中にある / 無ければ(曜日ごとなら)その曜日に時間帯がある。
bool isOpenOn(Event event, DateTime date) {
  final span = eventSpanOf(event);
  if (span == null) return false;
  final day = dayOf(date);
  if (day.isBefore(span.start) || day.isAfter(span.end)) return false;
  if (_isClosedDate(event, day)) return false;
  final openDates = event.openDates;
  if (openDates != null) return openDates.any((d) => isSameDay(dayOf(d), day));
  final slots = event.hours.slotsOn(day);
  return slots == null || slots.isNotEmpty;
}

/// 開催期間の最後の日。[until] が終了日より前なら [until]。
DateTime _lastOf(({DateTime start, DateTime end}) span, DateTime? until) {
  final limitDay = until == null ? null : dayOf(until);
  return limitDay != null && limitDay.isBefore(span.end) ? limitDay : span.end;
}

/// [from] 以降([from] を含む)で最初の開催日。[until](既定は終了日)までに無ければ null。
DateTime? nextOpenDay(Event event, DateTime from, {DateTime? until}) {
  final span = eventSpanOf(event);
  if (span == null) return null;
  final last = _lastOf(span, until);
  final fromDay = dayOf(from);
  final first = fromDay.isAfter(span.start) ? fromDay : span.start;
  final openDates = event.openDates;
  if (openDates != null) {
    for (final d in openDates.map(dayOf)) {
      if (d.isBefore(first) || _isClosedDate(event, d)) continue;
      return d.isAfter(last) ? null : d;
    }
    return null;
  }
  // 曜日のくり返しは7日で一巡するので、お休みの日の数 + 7日 を調べれば足りる。
  final tries = event.closedDates.length + 8;
  var d = first;
  for (var i = 0; !d.isAfter(last) && i < tries; i++) {
    if (isOpenOn(event, d)) return d;
    d = DateTime(d.year, d.month, d.day + 1);
  }
  return null;
}

/// [until](既定は終了日)以前で最後の開催日。[from] より前しか無ければ null。予約カレンダーの最後の日に使う。
DateTime? lastOpenDay(Event event, DateTime from, {DateTime? until}) {
  final span = eventSpanOf(event);
  if (span == null) return null;
  final last = _lastOf(span, until);
  final fromDay = dayOf(from);
  final first = fromDay.isAfter(span.start) ? fromDay : span.start;
  final openDates = event.openDates;
  if (openDates != null) {
    for (final d in openDates.map(dayOf).toList().reversed) {
      if (d.isAfter(last) || _isClosedDate(event, d)) continue;
      return d.isBefore(first) ? null : d;
    }
    return null;
  }
  final tries = event.closedDates.length + 8;
  var d = last;
  for (var i = 0; !d.isBefore(first) && i < tries; i++) {
    if (isOpenOn(event, d)) return d;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return null;
}

/// 今日が開催期間内なのに開催日でない(一覧カードの「本日休み」)。
/// 毎週・隔週などの決まりがある掲載は、開催日でない日はもともと開いていないだけなので false
/// (カードの日付バッジが「次回」の日付を出す)。
bool isClosedToday(Event event, DateTime now) {
  if (hasRecurrenceRule(event)) return false;
  final span = eventSpanOf(event);
  if (span == null) return false;
  final today = dayOf(now);
  if (today.isBefore(span.start) || today.isAfter(span.end)) return false;
  return !isOpenOn(event, today);
}
