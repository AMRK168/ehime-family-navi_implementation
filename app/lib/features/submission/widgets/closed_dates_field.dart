import 'package:flutter/material.dart';

import 'controlled_form_field.dart';
import 'date_chips_editor.dart';

/// お休みの日(臨時休業・休止日)の入力。チップで並べ、「お休みの日を追加」で期間内の日を選ぶ。
/// [firstDate] / [lastDate] が null の間(開始日が未入力)は追加できない。
/// [isCandidate] で選べる日を絞る(開催日の決め方・曜日ごとの時間で、もともと開催しない日は選ばせない)。
class ClosedDatesField extends ControlledFormField<List<DateTime>> {
  ClosedDatesField({
    super.key,
    required super.value,
    required ValueChanged<List<DateTime>> onChanged,
    required DateTime? firstDate,
    required DateTime? lastDate,
    bool Function(DateTime day)? isCandidate,
    super.enabled,
  }) : super(
         builder: (field) {
           void change(List<DateTime> next) {
             field.didChange(next);
             onChanged(next);
           }

           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Text(
                 'お休みの日(任意)',
                 style: Theme.of(field.context).textTheme.titleMedium,
               ),
               const SizedBox(height: 4),
               DateChipsEditor(
                 dates: field.value ?? const <DateTime>[],
                 onChanged: change,
                 firstDate: firstDate,
                 lastDate: lastDate,
                 isCandidate: isCandidate,
                 enabled: field.widget.enabled,
                 addLabel: 'お休みの日を追加',
                 addIcon: Icons.event_busy_outlined,
                 pickerHelpText: 'お休みの日を選ぶ',
                 deleteTooltip: 'お休みの日を消す',
               ),
             ],
           );
         },
       );
}
