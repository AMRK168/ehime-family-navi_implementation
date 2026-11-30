import 'package:flutter/material.dart';

import 'search_tones.dart';

/// 「どうやって探す?」の1枚。パステルのアイコン枠 + タイトル + 説明。
/// 高さは内容(文字の拡大を含む)で決まり、固定しない。
class SearchMethodCard extends StatelessWidget {
  const SearchMethodCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.tone,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final SearchTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: tone.background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: tone.foreground, size: 26),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(description, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
