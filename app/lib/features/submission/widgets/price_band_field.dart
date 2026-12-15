import 'package:flutter/material.dart';

import '../../../models/price_band.dart';
import 'controlled_form_field.dart';

/// 料金帯の選択(申請できる4つ)。[isRequired] なら未選択では送れない。
/// もう一度押すと選択を外せる(変更の申請で「変えない」に戻すため)。
class PriceBandField extends ControlledFormField<String?> {
  PriceBandField({
    super.key,
    required super.value,
    required ValueChanged<String?> onChanged,
    required String label,
    bool isRequired = false,
    String? helperText,
    super.enabled,
  }) : super(
         validator: (v) => isRequired && v == null ? '参加費を選んでください' : null,
         builder: (field) {
           final theme = Theme.of(field.context);
           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Text(label, style: theme.textTheme.titleMedium),
               if (helperText != null)
                 Text(helperText, style: theme.textTheme.bodySmall),
               const SizedBox(height: 4),
               Wrap(
                 spacing: 8,
                 runSpacing: 4,
                 children: [
                   for (final band in PriceBand.submittable)
                     ChoiceChip(
                       label: Text(PriceBand.labelOf(band)),
                       selected: field.value == band,
                       onSelected: field.widget.enabled
                           ? (selected) {
                               final next = selected ? band : null;
                               field.didChange(next);
                               onChanged(next);
                             }
                           : null,
                     ),
                 ],
               ),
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
