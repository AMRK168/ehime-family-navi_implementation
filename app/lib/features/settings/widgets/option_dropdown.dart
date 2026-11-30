import 'package:flutter/material.dart';

/// 「未選択」を含む選択式ドロップダウン(全項目任意のため先頭に未選択を置く)。
class OptionDropdown<T> extends StatelessWidget {
  const OptionDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T? value;

  /// (値, 表示名)の並び。
  final List<({T value, String label})> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T?>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem<T?>(child: const Text('選択しない')),
        for (final o in options)
          DropdownMenuItem<T?>(value: o.value, child: Text(o.label)),
      ],
      onChanged: onChanged,
    );
  }
}
