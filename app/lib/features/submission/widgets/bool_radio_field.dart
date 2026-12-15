import 'package:flutter/material.dart';

import 'controlled_form_field.dart';

/// 2択(はい / いいえ)の必須ラジオ。未選択のままでは送信できない([requiredMessage] を出す)。
/// 値は親が持つ(前回の内容のコピーで選択済みにできる)。
class BoolRadioField extends ControlledFormField<bool?> {
  BoolRadioField({
    super.key,
    required super.value,
    required ValueChanged<bool?> onChanged,
    required String title,
    required String trueTitle,
    required String falseTitle,
    required String requiredMessage,
    String? trueSubtitle,
    String? falseSubtitle,
  }) : super(
         validator: (v) => v == null ? requiredMessage : null,
         builder: (field) {
           final theme = Theme.of(field.context);
           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Text(title, style: theme.textTheme.titleMedium),
               RadioGroup<bool>(
                 groupValue: field.value,
                 onChanged: (v) {
                   field.didChange(v);
                   onChanged(v);
                 },
                 child: Column(
                   children: [
                     RadioListTile<bool>(
                       value: true,
                       title: Text(trueTitle),
                       subtitle: trueSubtitle == null ? null : Text(trueSubtitle),
                     ),
                     RadioListTile<bool>(
                       value: false,
                       title: Text(falseTitle),
                       subtitle: falseSubtitle == null ? null : Text(falseSubtitle),
                     ),
                   ],
                 ),
               ),
               if (field.errorText != null)
                 Padding(
                   padding: const EdgeInsets.only(left: 16),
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
