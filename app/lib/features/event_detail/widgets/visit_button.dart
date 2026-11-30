import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../event_detail_providers.dart';

/// 「行ってきた」ボタン。本人だけの非公開の記録で、コメント欄は無い。
/// 記録済みは「行ってきた✓」と表示し、もう一度押すと取り消す。
class VisitButton extends ConsumerWidget {
  const VisitButton({super.key, required this.eventId, required this.via});

  final String eventId;
  final String via;

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(eventVisitProvider(eventId).notifier).toggle(via: via);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final visit = ref.watch(eventVisitProvider(eventId));
    final visited = visit.valueOrNull != null;
    final failedToLoad = visit.hasError && !visit.hasValue;

    final Widget button;
    if (failedToLoad) {
      button = OutlinedButton.icon(
        onPressed: () => ref.invalidate(eventVisitProvider(eventId)),
        icon: const Icon(Icons.refresh),
        label: const Text('来訪記録を読み込めませんでした(再試行)'),
      );
    } else if (visited) {
      button = FilledButton.icon(
        onPressed: visit.isLoading ? null : () => _toggle(context, ref),
        icon: const Icon(Icons.check_circle),
        label: const Text('行ってきた✓'),
      );
    } else {
      button = FilledButton.tonalIcon(
        // 初回の読み込み中は記録済みかどうか分からないので押せない。
        onPressed: visit.isLoading ? null : () => _toggle(context, ref),
        icon: const Icon(Icons.flag_outlined),
        label: const Text('行ってきた'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        button,
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'あなただけに表示される記録です',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
