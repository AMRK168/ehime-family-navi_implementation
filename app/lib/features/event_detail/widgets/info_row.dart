import 'package:flutter/material.dart';

/// 詳細画面の「項目名 + 値」1行。値が無いときは呼び出し側が `—` を渡す。
/// [onTap] があればタップできる行(電話など)になる。
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.note,
    this.noteIsWarning = true,
    this.action,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;

  /// 値の下に出す補足(例: 「時刻は不明です。…」)。null なら出さない。
  final String? note;

  /// true なら補足を注意の色(error)で出す。false なら通常の小さい文字。
  final bool noteIsWarning;

  /// 値の下に置くボタンなど(例: 場所の「地図でルートを見る」)。null なら出さない。
  final Widget? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tappable = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: tappable ? scheme.primary : null,
                      decoration: tappable ? TextDecoration.underline : null,
                    ),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      note!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: noteIsWarning ? scheme.error : null,
                      ),
                    ),
                  ],
                  if (action != null) ...[const SizedBox(height: 6), action!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
