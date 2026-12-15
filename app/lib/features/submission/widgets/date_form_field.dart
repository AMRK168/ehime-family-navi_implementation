import 'package:flutter/material.dart';

import '../../common/format/date_format.dart';
import 'controlled_form_field.dart';

/// 日付だけを選ぶ入力(時刻は開催時間で別に持つ)。掲載フォーム・日程の変更・変更の申請で共用する。
///
/// 値は親が持つ(controlled)。[validator] が null を返せば検証OK。
class DateFormField extends ControlledFormField<DateTime?> {
  DateFormField({
    super.key,
    required String label,
    required super.value,
    required ValueChanged<DateTime?> onChanged,
    required DateTime firstDate,
    required DateTime lastDate,
    super.validator,
    super.enabled,
    bool clearable = false,
  }) : super(
         builder: (field) {
           final context = field.context;
           final last = lastDate.isBefore(firstDate) ? firstDate : lastDate;
           Future<void> pick() async {
             final current = field.value ?? firstDate;
             final initial = current.isBefore(firstDate)
                 ? firstDate
                 : current.isAfter(last)
                 ? last
                 : current;
             final date = await showDatePicker(
               context: context,
               initialDate: initial,
               firstDate: firstDate,
               lastDate: last,
             );
             if (date == null || !context.mounted) return;
             final picked = DateUtils.dateOnly(date);
             field.didChange(picked);
             onChanged(picked);
           }

           final current = field.value;
           return InkWell(
             borderRadius: BorderRadius.circular(16),
             onTap: field.widget.enabled ? pick : null,
             child: InputDecorator(
               decoration: InputDecoration(
                 labelText: label,
                 errorText: field.errorText,
                 enabled: field.widget.enabled,
                 suffixIcon: clearable && current != null
                     ? IconButton(
                         icon: const Icon(Icons.clear),
                         tooltip: '日付をクリア',
                         onPressed: field.widget.enabled
                             ? () {
                                 field.didChange(null);
                                 onChanged(null);
                               }
                             : null,
                       )
                     : const Icon(Icons.event),
               ),
               child: Text(current == null ? '選択してください' : formatDateJa(current)),
             ),
           );
         },
       );
}
