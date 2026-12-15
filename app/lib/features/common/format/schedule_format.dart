import 'package:intl/intl.dart';

import '../../../core/util/open_days.dart';
import '../../../models/event.dart';
import '../../../models/event_schedule.dart';

// 開催時間・お休みの表示文(business_listing_spec_v2.md 3.3)。
//   時間   10:00〜17:00(土・日は 9:00〜18:00)
//   お休み 毎週月曜、12月8日(火)

/// `09:00` → `9:00`(時の先頭の0を落とす。`formatTimeJa` と同じ見た目)。
String _time(String hhmm) =>
    hhmm.length == 5 && hhmm.startsWith('0') ? hhmm.substring(1) : hhmm;

/// `10:00〜12:00、13:00〜16:00`。
String slotsText(List<TimeSlot> slots) =>
    slots.map((s) => '${_time(s.open)}〜${_time(s.close)}').join('、');

/// 開催時間の表示。時間未定(unknown)・時間帯が1つも無いときは null。
///
/// 曜日ごとのときは、いちばん多くの曜日で使われている時間を基本にして、違う曜日を括弧で添える。
String? hoursText(EventHours hours) {
  switch (hours.mode) {
    case HoursMode.unknown:
      return null;
    case HoursMode.daily:
      return hours.slots.isEmpty ? null : slotsText(hours.slots);
    case HoursMode.weekly:
      // 時間の文 → その時間の曜日(月曜始まり)。休みの曜日は「お休み」の行で出す。
      final groups = <String, List<String>>{};
      for (final key in EventHours.displayOrder) {
        final slots = hours.days[key] ?? const <TimeSlot>[];
        if (slots.isEmpty) continue;
        groups.putIfAbsent(slotsText(slots), () => []).add(key);
      }
      if (groups.isEmpty) return null;
      var base = groups.keys.first;
      for (final entry in groups.entries) {
        if (entry.value.length > groups[base]!.length) base = entry.key;
      }
      final exceptions = [
        for (final entry in groups.entries)
          if (entry.key != base) '${_dayList(entry.value)}は ${entry.key}',
      ];
      return exceptions.isEmpty ? base : '$base(${exceptions.join('、')})';
  }
}

/// `土・日`。
String _dayList(List<String> keys) =>
    keys.map((k) => EventHours.weekdayLabels[k]).join('・');

/// お休みの表示。曜日の定休日と、今日以降で期間内のお休みの日。何も無ければ null。
String? closedText(Event event, {DateTime? now}) {
  final parts = <String>[];
  final hours = event.hours;
  if (hours.mode == HoursMode.weekly) {
    final closed = [
      for (final key in EventHours.displayOrder)
        if ((hours.days[key] ?? const <TimeSlot>[]).isEmpty) key,
    ];
    if (closed.isNotEmpty) parts.add('毎週${_dayList(closed)}曜');
  }
  final today = dayOf(now ?? DateTime.now());
  final span = eventSpanOf(event);
  final dates = [
    for (final d in event.closedDates.map(dayOf))
      if (!d.isBefore(today) &&
          (span == null || (!d.isBefore(span.start) && !d.isAfter(span.end))))
        d,
  ]..sort();
  final format = DateFormat('M月d日(E)', 'ja_JP');
  parts.addAll(dates.map(format.format));
  return parts.isEmpty ? null : parts.join('、');
}
