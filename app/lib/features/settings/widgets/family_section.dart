import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../attribute_options.dart';
import '../settings_providers.dart';
import 'multi_choice_chips.dart';
import 'option_dropdown.dart';

/// 家族構成(大人の人数・子どもの人数・子どもの年齢帯)。すべて任意の選択式。
class FamilySection extends ConsumerWidget {
  const FamilySection({super.key});

  static final List<({int value, String label})> _counts = [
    for (var i = 0; i <= kMaxPeople; i++) (value: i, label: '$i人'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(attributeDraftProvider);
    final notifier = ref.read(attributeDraftProvider.notifier);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('家族構成', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OptionDropdown<int>(
                label: '大人の人数',
                value: draft.adults,
                options: _counts,
                onChanged: notifier.setAdults,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OptionDropdown<int>(
                label: '子どもの人数',
                value: draft.children,
                options: _counts,
                onChanged: notifier.setChildren,
              ),
            ),
          ],
        ),
        if ((draft.children ?? 0) > 0) ...[
          const SizedBox(height: 12),
          Text('子どもの年齢帯(複数選択可)', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 4),
          MultiChoiceChips(
            options: kChildAgeBandOptions,
            selected: draft.childAgeBands,
            onToggle: notifier.toggleChildAgeBand,
          ),
        ],
      ],
    );
  }
}
