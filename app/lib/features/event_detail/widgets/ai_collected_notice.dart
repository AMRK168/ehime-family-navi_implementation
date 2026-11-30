import 'package:flutter/material.dart';

import '../../../models/event.dart';
import '../../common/format/date_format.dart';
import 'external_launcher.dart';

/// AI収集イベント(`source == ai_collected`)の出典と注釈。情報の揃い具合に関係なく常に出す。
/// 「公式ページを開く」は無効化しない。URL が無い/不正なときは押したときにエラーを出す。
class AiCollectedNotice extends StatelessWidget {
  const AiCollectedNotice({super.key, required this.event});

  final Event event;

  static const String notice =
      'この情報はAIが自動収集したもので、誤りを含む場合があります。'
      '正確な情報は公式ページでご確認ください';

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await ExternalLauncher.openUrl(event.sourceUrl)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('公式ページを開けませんでした。URLが無効か、開けるアプリがありません')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 20, color: scheme.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(notice, style: theme.textTheme.bodyMedium),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '情報元: ${ExternalLauncher.hostOf(event.sourceUrl) ?? kNoValue}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _open(context),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('公式ページを開く'),
            ),
          ],
        ),
      ),
    );
  }
}
