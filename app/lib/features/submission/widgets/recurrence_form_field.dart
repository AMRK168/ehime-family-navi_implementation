import 'package:flutter/material.dart';

import '../../../models/event_recurrence.dart';
import '../../../models/event_schedule.dart';
import '../../common/format/recurrence_format.dart';
import '../recurrence_draft.dart';
import 'controlled_form_field.dart';
import 'date_chips_editor.dart';

/// 開催日が1日も無いときの文(送信できない)。
const String kNoOpenDaysMessage = '開催日が1日もありません';

/// 決め方の選択肢の表示名。
const Map<RecurrenceType, String> kRecurrenceTypeLabels = {
  RecurrenceType.daily: '期間中毎日',
  RecurrenceType.weekly: '毎週',
  RecurrenceType.biweekly: '隔週',
  RecurrenceType.monthly: '毎月',
  RecurrenceType.dates: '日付を選ぶ',
};

/// 「開催日の決め方」の入力(期間中毎日 / 毎週 / 隔週 / 毎月 / 日付を選ぶ)。申請フォームと日程の変更で共用する。
///
/// [preview] は今の入力で展開した開催日(開始日が未入力なら null)で、下に「開催日: 12/5(土)、… ほか全◯日」を出す。
/// [noOpenDays] が true なら [kNoOpenDaysMessage] を出し、送信できない。
/// 日付を選ぶ は [firstDate]〜[lastDate](開催期間)の中だけ選べる。
class RecurrenceFormField extends ControlledFormField<RecurrenceDraft> {
  RecurrenceFormField({
    super.key,
    required super.value,
    required ValueChanged<RecurrenceDraft> onChanged,
    required DateTime? firstDate,
    required DateTime? lastDate,
    required List<DateTime>? preview,
    required bool noOpenDays,
    super.enabled,
  }) : super(
         validator: (v) =>
             v?.validate() ?? (noOpenDays ? kNoOpenDaysMessage : null),
         builder: (field) {
           final draft = field.value ?? const RecurrenceDraft();
           final enabled = field.widget.enabled;
           final theme = Theme.of(field.context);
           final errorStyle = theme.textTheme.bodySmall?.copyWith(
             color: theme.colorScheme.error,
           );
           void change(RecurrenceDraft next) {
             field.didChange(next);
             onChanged(next);
           }

           final usesWeekdays = draft.type == RecurrenceType.weekly ||
               draft.type == RecurrenceType.biweekly ||
               draft.type == RecurrenceType.monthly;
           final draftError = draft.validate();
           final error = field.errorText;
           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Text('開催日の決め方', style: theme.textTheme.titleMedium),
               const SizedBox(height: 8),
               Wrap(
                 spacing: 8,
                 runSpacing: 4,
                 children: [
                   for (final entry in kRecurrenceTypeLabels.entries)
                     ChoiceChip(
                       label: Text(entry.value),
                       selected: draft.type == entry.key,
                       onSelected: enabled
                           ? (_) => change(draft.copyWith(type: entry.key))
                           : null,
                     ),
                 ],
               ),
               if (draft.type == RecurrenceType.monthly) ...[
                 const SizedBox(height: 8),
                 Wrap(
                   spacing: 6,
                   runSpacing: 4,
                   children: [
                     for (var w = 1; w <= 5; w++)
                       FilterChip(
                         label: Text('第$w'),
                         selected: draft.weeks.contains(w),
                         onSelected: enabled
                             ? (on) => change(
                                 draft.copyWith(
                                   weeks: on
                                       ? {...draft.weeks, w}
                                       : ({...draft.weeks}..remove(w)),
                                 ),
                               )
                             : null,
                       ),
                   ],
                 ),
               ],
               if (usesWeekdays) ...[
                 const SizedBox(height: 8),
                 Wrap(
                   spacing: 6,
                   runSpacing: 4,
                   children: [
                     for (final key in EventHours.displayOrder)
                       FilterChip(
                         label: Text(EventHours.weekdayLabels[key]!),
                         selected: draft.weekdays.contains(key),
                         onSelected: enabled
                             ? (on) => change(
                                 draft.copyWith(
                                   weekdays: on
                                       ? {...draft.weekdays, key}
                                       : ({...draft.weekdays}..remove(key)),
                                 ),
                               )
                             : null,
                       ),
                   ],
                 ),
               ],
               if (draft.type == RecurrenceType.biweekly)
                 Padding(
                   padding: const EdgeInsets.only(top: 4),
                   child: Text(
                     '開始日の週から2週ごとに開催します',
                     style: theme.textTheme.bodySmall,
                   ),
                 ),
               if (draft.type == RecurrenceType.dates) ...[
                 const SizedBox(height: 8),
                 DateChipsEditor(
                   dates: draft.dates,
                   onChanged: (d) => change(draft.copyWith(dates: d)),
                   firstDate: firstDate,
                   lastDate: lastDate,
                   enabled: enabled,
                   addLabel: '開催日を追加',
                   pickerHelpText: '開催日を選ぶ',
                   deleteTooltip: '開催日を消す',
                 ),
               ],
               if (preview != null && draftError == null) ...[
                 const SizedBox(height: 8),
                 if (preview.isNotEmpty)
                   Text(openDatesPreview(preview), style: theme.textTheme.bodyMedium)
                 else if (noOpenDays)
                   Text(kNoOpenDaysMessage, style: errorStyle)
                 else
                   Text('開催日: なし(残りはすべてお休みの日です)', style: theme.textTheme.bodyMedium),
               ],
               // 開催日が無いことは上の行でいつも最新の入力から出す(検証の結果は、ほかの項目の変更で古くなるため出さない)。
               if (error != null && error != kNoOpenDaysMessage)
                 Padding(
                   padding: const EdgeInsets.only(top: 4),
                   child: Text(error, style: errorStyle),
                 ),
             ],
           );
         },
       );
}
