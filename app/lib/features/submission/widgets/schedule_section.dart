import 'package:flutter/material.dart';

import '../../../core/util/date_codec.dart';
import '../../../core/util/open_days.dart';
import '../../../core/util/recurrence_dates.dart';
import '../hours_draft.dart';
import '../recurrence_draft.dart';
import '../submit_validators.dart';
import 'closed_dates_field.dart';
import 'date_form_field.dart';
import 'hours_form_field.dart';
import 'recurrence_form_field.dart';

/// 開催日程の入力(開始日・終了日・開催日の決め方・時間・お休みの日)。申請フォームと日程の変更シートで共用する。
///
/// 値は親が持つ。期間を変えたら、期間の外になったお休みの日・選んだ開催日は自動で外す。
/// 開催日の決め方の下に、今の入力で決まる開催日を出す(backend の expandOpenDates と同じ規則)。
class ScheduleSection extends StatelessWidget {
  const ScheduleSection({
    super.key,
    required this.start,
    required this.end,
    required this.recurrence,
    required this.hours,
    required this.closedDates,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onRecurrenceChanged,
    required this.onHoursChanged,
    required this.onClosedDatesChanged,
    required this.firstDate,
    required this.lastDate,
    this.endLabel = '終了日(1日だけなら空欄)',
    this.endClearable = true,
    this.allowAllClosed = false,
    this.enabled = true,
  });

  final DateTime? start;
  final DateTime? end;
  final RecurrenceDraft recurrence;
  final HoursDraft hours;
  final List<DateTime> closedDates;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final ValueChanged<RecurrenceDraft> onRecurrenceChanged;
  final ValueChanged<HoursDraft> onHoursChanged;
  final ValueChanged<List<DateTime>> onClosedDatesChanged;

  /// 選べる日付の範囲(日程の変更では今の開催期間)。
  final DateTime firstDate;
  final DateTime lastDate;
  final String endLabel;
  final bool endClearable;

  /// true なら、お休みの日で残りの開催日を全部休みにしてもよい(日程の変更。急な事情で残りを休む場合)。
  /// 期間・決まり・時間だけで開催日が無いのは、どちらでも送れない。
  final bool allowAllClosed;
  final bool enabled;

  /// 期間の外のお休みの日・選んだ開催日を外す。
  void _dropOutside(DateTime? s, DateTime? e) {
    if (s == null) return;
    final last = e ?? s;
    final kept = [
      for (final d in closedDates)
        if (!d.isBefore(s) && !d.isAfter(last)) d,
    ];
    if (kept.length != closedDates.length) onClosedDatesChanged(kept);
    final within = recurrence.withinPeriod(s, last);
    if (!identical(within, recurrence)) onRecurrenceChanged(within);
  }

  @override
  Widget build(BuildContext context) {
    final today = dayOf(DateTime.now());
    final s = start;
    final periodEnd = s == null ? null : (end ?? s);
    final pickFirst = s == null ? null : (s.isBefore(today) ? today : s);
    // 決まり・時間で開催する日(お休みの日を除く前)と、実際の開催日。
    final rule = recurrence.toRecurrence();
    final hoursValue = hours.toHours();
    final ruleDays = s == null
        ? null
        : expandOpenDates(start: s, end: periodEnd!, recurrence: rule, hours: hoursValue);
    final preview = s == null
        ? null
        : expandOpenDates(
            start: s,
            end: periodEnd!,
            recurrence: rule,
            hours: hoursValue,
            closedDates: closedDates,
          );
    final blocking = allowAllClosed ? ruleDays : preview;
    final ruleYmd = {for (final d in ruleDays ?? const <DateTime>[]) formatYmd(d)};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DateFormField(
          label: '開始日',
          value: start,
          enabled: enabled,
          firstDate: firstDate,
          lastDate: lastDate,
          onChanged: (v) {
            onStartChanged(v);
            _dropOutside(v, end);
          },
          validator: (v) => v == null ? '開始日を選んでください' : null,
        ),
        const SizedBox(height: 16),
        DateFormField(
          label: endLabel,
          value: end,
          enabled: enabled,
          firstDate: start ?? firstDate,
          lastDate: lastDate,
          clearable: endClearable,
          onChanged: (v) {
            onEndChanged(v);
            _dropOutside(start, v);
          },
          validator: (v) => validateDateOrder(start, v),
        ),
        const SizedBox(height: 16),
        RecurrenceFormField(
          value: recurrence,
          enabled: enabled,
          firstDate: pickFirst,
          lastDate: periodEnd,
          preview: preview,
          noOpenDays: blocking != null && blocking.isEmpty,
          onChanged: onRecurrenceChanged,
        ),
        const SizedBox(height: 16),
        HoursFormField(
          value: hours,
          enabled: enabled,
          onChanged: onHoursChanged,
        ),
        const SizedBox(height: 16),
        ClosedDatesField(
          value: closedDates,
          enabled: enabled,
          firstDate: pickFirst,
          lastDate: periodEnd,
          // 決まり・曜日ごとの時間で、もともと開催しない日は選ばせない。
          isCandidate: (d) => ruleYmd.contains(formatYmd(d)),
          onChanged: onClosedDatesChanged,
        ),
      ],
    );
  }
}
