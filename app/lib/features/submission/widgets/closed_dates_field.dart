import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/util/open_days.dart';
import 'controlled_form_field.dart';

/// お休みの日(臨時休業・休止日)の入力。チップで並べ、「お休みの日を追加」で期間内の日を選ぶ。
/// [firstDate] / [lastDate] が null の間(開始日が未入力)は追加できない。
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
           final context = field.context;
           final theme = Theme.of(context);
           final dates = field.value ?? const <DateTime>[];
           final enabled = field.widget.enabled;
           final format = DateFormat('M月d日(E)', 'ja_JP');
           void change(List<DateTime> next) {
             field.didChange(next);
             onChanged(next);
           }

           bool selectable(DateTime d) =>
               !dates.any((c) => isSameDay(c, d)) &&
               (isCandidate?.call(d) ?? true);

           Future<void> add(DateTime first, DateTime last) async {
             DateTime? initial;
             for (var d = first; !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) {
               if (selectable(d)) {
                 initial = d;
                 break;
               }
             }
             if (initial == null) {
               ScaffoldMessenger.of(context).showSnackBar(
                 const SnackBar(content: Text('追加できる日がありません')),
               );
               return;
             }
             final picked = await showDatePicker(
               context: context,
               initialDate: initial,
               firstDate: first,
               lastDate: last,
               selectableDayPredicate: selectable,
               helpText: 'お休みの日を選ぶ',
             );
             if (picked == null) return;
             change([...dates, dayOf(picked)]..sort());
           }

           final first = firstDate == null ? null : dayOf(firstDate);
           final last = lastDate == null ? null : dayOf(lastDate);
           final canAdd = enabled &&
               first != null &&
               last != null &&
               !last.isBefore(first);
           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Text('お休みの日(任意)', style: theme.textTheme.titleMedium),
               const SizedBox(height: 4),
               Wrap(
                 spacing: 8,
                 runSpacing: 4,
                 crossAxisAlignment: WrapCrossAlignment.center,
                 children: [
                   for (final d in dates)
                     InputChip(
                       label: Text(format.format(d)),
                       isEnabled: enabled,
                       onDeleted: () =>
                           change([...dates]..removeWhere((c) => isSameDay(c, d))),
                       deleteButtonTooltipMessage: 'お休みの日を消す',
                     ),
                   TextButton.icon(
                     onPressed: canAdd ? () => add(first, last) : null,
                     icon: const Icon(Icons.event_busy_outlined, size: 18),
                     label: const Text('お休みの日を追加'),
                   ),
                 ],
               ),
               if (first == null)
                 Text('先に開始日を選んでください', style: theme.textTheme.bodySmall),
             ],
           );
         },
       );
}
