import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../models/thread.dart';
import '../../common/format/date_format.dart';
import '../../thread/thread_providers.dart';
import '../../thread/widgets/thread_status_chip.dart';
import '../../thread/widgets/unread_dot.dart';

/// 「イベント掲載」タブのフォームの上に出す「申請の履歴」(運営とのやりとりの一覧)。
/// 状態(確認中 / 掲載中 / 見送り)と未読の印つき。1件も無ければ何も出さない。押すとスレッド画面を開く。
class SubmissionHistorySection extends ConsumerWidget {
  const SubmissionHistorySection({super.key});

  static const String heading = '申請の履歴';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threads = ref.watch(threadsProvider).valueOrNull ?? const [];
    if (threads.isEmpty) return const SizedBox.shrink();
    final unread = ref.watch(unreadThreadIdsProvider);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(heading, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (final t in threads)
                  _HistoryTile(
                    thread: t,
                    unread: unread.contains(t.threadId),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.thread, required this.unread});

  final ThreadSummary thread;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(thread.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('最後のやりとり ${formatMonthDayTime(thread.lastMessageAt)}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (unread) ...[const UnreadDot(), const SizedBox(width: 8)],
          ThreadStatusChip(status: thread.submissionStatus),
        ],
      ),
      onTap: () => AppRouter.openThread(
        context,
        threadId: thread.threadId,
        title: thread.title,
      ),
    );
  }
}
