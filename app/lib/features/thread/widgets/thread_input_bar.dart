import 'package:flutter/material.dart';

/// スレッド画面の下の入力欄と送信ボタン。送信中と空のときは押せない。
class ThreadInputBar extends StatelessWidget {
  const ThreadInputBar({
    super.key,
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  static const int maxLength = 1000;
  static const String hint = 'お客様などの個人情報は書かないでください';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: !sending,
                maxLength: maxLength,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(hintText: hint),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final canSend = !sending && value.text.trim().isNotEmpty;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: IconButton.filled(
                    tooltip: '送信',
                    onPressed: canSend ? onSend : null,
                    icon: sending
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
