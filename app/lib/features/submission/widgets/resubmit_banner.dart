import 'package:flutter/material.dart';

/// 再申請のときにフォームの上へ出す案内。[onCancel] で通常の申請に戻す(入力はそのまま)。
class ResubmitBanner extends StatelessWidget {
  const ResubmitBanner({super.key, required this.title, required this.onCancel});

  /// 元のイベント名。
  final String title;
  final VoidCallback onCancel;

  static const String label = '再申請(前回の内容をコピーしました)';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.content_copy_outlined, color: scheme.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                Text(
                  '$title ・ 開催日は入れ直してください',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onCancel, child: const Text('やめる')),
        ],
      ),
    );
  }
}
