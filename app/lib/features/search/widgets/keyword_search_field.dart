import 'dart:async';

import 'package:flutter/material.dart';

/// 検索入力欄。入力が止まって 400ms 後、または送信(キーボードの検索)で [onSearch] を呼ぶ。
class KeywordSearchField extends StatefulWidget {
  const KeywordSearchField({
    super.key,
    required this.controller,
    required this.onSearch,
  });

  final TextEditingController controller;

  /// 確定した入力(未トリム)。
  final ValueChanged<String> onSearch;

  static const Duration debounce = Duration(milliseconds: 400);

  @override
  State<KeywordSearchField> createState() => _KeywordSearchFieldState();
}

class _KeywordSearchFieldState extends State<KeywordSearchField> {
  Timer? _timer;

  void _onChanged(String text) {
    _timer?.cancel();
    _timer = Timer(KeywordSearchField.debounce, () => widget.onSearch(text));
  }

  void _submit(String text) {
    _timer?.cancel();
    widget.onSearch(text);
  }

  void _clear() {
    _timer?.cancel();
    widget.controller.clear();
    widget.onSearch('');
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: widget.controller,
        textInputAction: TextInputAction.search,
        onChanged: _onChanged,
        onSubmitted: _submit,
        decoration: InputDecoration(
          hintText: 'イベント名・場所・ことばで探す',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: widget.controller,
            builder: (context, value, _) => value.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'クリア',
                    onPressed: _clear,
                  ),
          ),
        ),
      ),
    );
  }
}
