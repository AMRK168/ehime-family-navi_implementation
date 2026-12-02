import 'package:flutter/material.dart';

/// お出かけ前の確認を促す注意書き。時刻の有無・情報元(AI収集/ユーザー掲載)に関係なく、すべてのイベントに出す。
/// 日時や内容は変わることがあり、アプリの情報だけを頼りに現地へ行って空振りしないようにするため。
class VisitCautionNote extends StatelessWidget {
  const VisitCautionNote({super.key});

  static const String text =
      'お出かけの前に、開催日時・場所・内容に変更がないか、主催者へご確認ください。'
      '天候などにより中止・変更になる場合があります。';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.campaign_outlined, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
          ],
        ),
      ),
    );
  }
}
