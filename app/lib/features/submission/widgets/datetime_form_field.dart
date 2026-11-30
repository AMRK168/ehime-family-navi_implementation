import 'package:flutter/material.dart';

import '../../common/format/date_format.dart';

/// 日付 → 時刻の順に選ぶ日時入力。掲載フォームと編集シートで共用する。
///
/// 値は親が持つ(controlled)。[validator] が null を返せば検証OK。
class DateTimeFormField extends FormField<DateTime> {
  DateTimeFormField({
    super.key,
    required String label,
    required DateTime? value,
    required ValueChanged<DateTime?> onChanged,
    required DateTime firstDate,
    required DateTime lastDate,
    super.validator,
    bool clearable = false,
  }) : super(
         initialValue: value,
         builder: (field) {
           final context = field.context;
           Future<void> pick() async {
             final current = field.value;
             final date = await showDatePicker(
               context: context,
               initialDate: current ?? firstDate,
               firstDate: firstDate,
               lastDate: lastDate,
             );
             if (date == null || !context.mounted) return;
             final time = await showTimePicker(
               context: context,
               initialTime: current != null
                   ? TimeOfDay.fromDateTime(current)
                   : const TimeOfDay(hour: 10, minute: 0),
             );
             if (time == null) return;
             final picked = DateTime(
               date.year,
               date.month,
               date.day,
               time.hour,
               time.minute,
             );
             field.didChange(picked);
             onChanged(picked);
           }

           final current = field.value;
           return InkWell(
             borderRadius: BorderRadius.circular(16),
             onTap: pick,
             child: InputDecorator(
               decoration: InputDecoration(
                 labelText: label,
                 errorText: field.errorText,
                 suffixIcon: clearable && current != null
                     ? IconButton(
                         icon: const Icon(Icons.clear),
                         tooltip: '日時をクリア',
                         onPressed: () {
                           field.didChange(null);
                           onChanged(null);
                         },
                       )
                     : const Icon(Icons.event),
               ),
               child: Text(
                 current == null ? '選択してください' : formatDateTimeJa(current),
               ),
             ),
           );
         },
       );
}
