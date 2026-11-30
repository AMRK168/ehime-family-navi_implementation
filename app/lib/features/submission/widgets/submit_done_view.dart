import 'package:flutter/material.dart';

/// 申請完了画面。フォームを初期化して続けて申請できる。
class SubmitDoneView extends StatelessWidget {
  const SubmitDoneView({super.key, required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 72,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              '申請を受け付けました',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '運営からご連絡のうえ掲載します',
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            OutlinedButton(onPressed: onReset, child: const Text('続けて申請する')),
          ],
        ),
      ),
    );
  }
}
