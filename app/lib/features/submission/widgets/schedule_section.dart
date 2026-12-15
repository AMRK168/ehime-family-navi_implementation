import 'package:flutter/material.dart';

import '../../../core/util/open_days.dart';
import '../../../models/event_schedule.dart';
import '../hours_draft.dart';
import '../submit_validators.dart';
import 'closed_dates_field.dart';
import 'date_form_field.dart';
import 'hours_form_field.dart';

/// 開催日程の入力(開始日・終了日・開催時間・お休みの日)。申請フォームと日程の変更シートで共用する。
///
/// 値は親が持つ。期間を変えたら、期間の外になったお休みの日は自動で外す。
class ScheduleSection extends StatelessWidget {
  const ScheduleSection({
    super.key,
    required this.start,
    required this.end,
    required this.hours,
    required this.closedDates,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onHoursChanged,
    required this.onClosedDatesChanged,
    required this.firstDate,
    required this.lastDate,
    this.endLabel = '終了日(1日だけなら空欄)',
    this.endClearable = true,
    this.enabled = true,
  });

  final DateTime? start;
  final DateTime? end;
  final HoursDraft hours;
  final List<DateTime> closedDates;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final ValueChanged<HoursDraft> onHoursChanged;
  final ValueChanged<List<DateTime>> onClosedDatesChanged;

  /// 選べる日付の範囲(日程の変更では今の開催期間)。
  final DateTime firstDate;
  final DateTime lastDate;
  final String endLabel;
  final bool endClearable;
  final bool enabled;

  /// 期間の外のお休みの日を外す。
  void _dropOutside(DateTime? s, DateTime? e) {
    if (s == null) return;
    final last = e ?? s;
    final kept = [
      for (final d in closedDates)
        if (!d.isBefore(s) && !d.isAfter(last)) d,
    ];
    if (kept.length != closedDates.length) onClosedDatesChanged(kept);
  }

  @override
  Widget build(BuildContext context) {
    final today = dayOf(DateTime.now());
    final s = start;
    final closedFirst = s == null ? null : (s.isBefore(today) ? today : s);
    final closedLast = s == null ? null : (end ?? s);
    final weekly = hours.mode == HoursMode.weekly;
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
        HoursFormField(
          value: hours,
          enabled: enabled,
          onChanged: onHoursChanged,
        ),
        const SizedBox(height: 16),
        ClosedDatesField(
          value: closedDates,
          enabled: enabled,
          firstDate: closedFirst,
          lastDate: closedLast,
          // 曜日ごとの定休日は、もともと開催しないので選ばせない。
          isCandidate: (d) =>
              !weekly || !hours.isClosed(EventHours.weekdayKeyOf(d)),
          onChanged: onClosedDatesChanged,
        ),
      ],
    );
  }
}
