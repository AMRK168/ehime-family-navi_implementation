import 'package:flutter/material.dart';

import '../attribute_options.dart';

/// 複数選択のチップ群(子どもの年齢帯・興味カテゴリで共用)。
class MultiChoiceChips extends StatelessWidget {
  const MultiChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onToggle,
  });

  final List<AttributeOption> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final o in options)
          FilterChip(
            label: Text(o.label),
            selected: selected.contains(o.value),
            onSelected: (_) => onToggle(o.value),
          ),
      ],
    );
  }
}
