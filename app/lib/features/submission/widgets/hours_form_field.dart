import 'package:flutter/material.dart';

import '../../../models/event_schedule.dart';
import '../hours_draft.dart';
import 'controlled_form_field.dart';
import 'time_slots_editor.dart';

/// 開催時間の入力(「毎日同じ」「曜日ごと」「未定」。1日2つまで)。申請フォームと日程の変更で共用する。
class HoursFormField extends ControlledFormField<HoursDraft> {
  HoursFormField({
    super.key,
    required super.value,
    required ValueChanged<HoursDraft> onChanged,
    super.enabled,
  }) : super(
         validator: (v) => v?.validate(),
         builder: (field) {
           final draft = field.value ?? const HoursDraft();
           final enabled = field.widget.enabled;
           final theme = Theme.of(field.context);
           void change(HoursDraft next) {
             field.didChange(next);
             onChanged(next);
           }

           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Text('開催時間', style: theme.textTheme.titleMedium),
               const SizedBox(height: 8),
               SegmentedButton<HoursMode>(
                 segments: const [
                   ButtonSegment(value: HoursMode.daily, label: Text('毎日同じ')),
                   ButtonSegment(value: HoursMode.weekly, label: Text('曜日ごと')),
                   ButtonSegment(value: HoursMode.unknown, label: Text('未定')),
                 ],
                 selected: {draft.mode},
                 onSelectionChanged: enabled
                     ? (s) => change(draft.withMode(s.first))
                     : null,
               ),
               const SizedBox(height: 8),
               switch (draft.mode) {
                 HoursMode.unknown => Text(
                   '時間は「未定」として掲載します',
                   style: theme.textTheme.bodySmall,
                 ),
                 HoursMode.daily => TimeSlotsEditor(
                   slots: draft.daily,
                   enabled: enabled,
                   onChanged: (s) => change(draft.withDaily(s)),
                 ),
                 HoursMode.weekly => Column(
                   children: [
                     for (final day in EventHours.displayOrder)
                       _WeekdayRow(
                         day: day,
                         draft: draft,
                         enabled: enabled,
                         onChanged: change,
                       ),
                   ],
                 ),
               },
               if (field.errorText != null)
                 Padding(
                   padding: const EdgeInsets.only(top: 4),
                   child: Text(
                     field.errorText!,
                     style: theme.textTheme.bodySmall?.copyWith(
                       color: theme.colorScheme.error,
                     ),
                   ),
                 ),
             ],
           );
         },
       );
}

/// 曜日ごとの1行(曜日名・休みの切り替え・時間帯)。
class _WeekdayRow extends StatelessWidget {
  const _WeekdayRow({
    required this.day,
    required this.draft,
    required this.enabled,
    required this.onChanged,
  });

  final String day;
  final HoursDraft draft;
  final bool enabled;
  final ValueChanged<HoursDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final closed = draft.isClosed(day);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              EventHours.weekdayLabels[day]!,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          FilterChip(
            label: const Text('休み'),
            selected: closed,
            onSelected: enabled
                ? (v) => onChanged(draft.withClosed(day, v))
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: closed
                ? const SizedBox.shrink()
                : TimeSlotsEditor(
                    slots: draft.slotsOf(day),
                    enabled: enabled,
                    onChanged: (s) => onChanged(draft.withDay(day, s)),
                  ),
          ),
        ],
      ),
    );
  }
}
