import 'package:flutter/material.dart';

/// 使い方ガイド(3ステップ)。
class GuideCard extends StatelessWidget {
  const GuideCard({super.key});

  static const _steps = <(IconData, String)>[
    (Icons.search, '探す: キーワード・地図・日付などでイベントを見つけます'),
    (Icons.event_available_outlined, '予定に入れる: 行く日を決めると、スケジュールに入ります'),
    (Icons.check_circle_outline, '記録する: 行ったら「行ってきた」を押します(自分だけに表示されます)'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'えひめファミリーナビの使い方',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            for (final (icon, text) in _steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 22, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(text, style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
