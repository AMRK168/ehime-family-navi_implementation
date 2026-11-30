import 'package:flutter/material.dart';

/// 電話番号の掲載可否ラジオ(必須選択。未選択のままでは送信できない)。
/// `true` = 掲載してよい / `false` = 掲載しない(運営連絡用のみ)。
class PhonePublishRadio extends FormField<bool> {
  PhonePublishRadio({
    super.key,
    required bool? value,
    required ValueChanged<bool?> onChanged,
  }) : super(
         initialValue: value,
         validator: (v) => v == null ? '掲載の可否を選んでください' : null,
         builder: (field) {
           final theme = Theme.of(field.context);
           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Text('電話番号の掲載(必須)', style: theme.textTheme.titleMedium),
               RadioGroup<bool>(
                 groupValue: field.value,
                 onChanged: (v) {
                   field.didChange(v);
                   onChanged(v);
                 },
                 child: const Column(
                   children: [
                     RadioListTile<bool>(
                       value: true,
                       title: Text('掲載してよい'),
                       subtitle: Text('承認後、掲載情報に電話番号を公開します'),
                     ),
                     RadioListTile<bool>(
                       value: false,
                       title: Text('掲載しない(運営連絡用のみ)'),
                       subtitle: Text('運営の確認にだけ使い、公開しません'),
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
