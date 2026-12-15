import 'package:flutter/material.dart';

import '../../../models/event.dart';
import '../../common/format/date_format.dart';
import '../../common/format/recurrence_format.dart';
import '../../common/format/schedule_format.dart';
import '../../thread/widgets/unread_dot.dart';
import '../listing_status.dart';

/// 掲載管理の1件(状態・タイトル・期間・残り日数・操作ボタン)。
/// 掲載中なら「日程・お休みを変更」「取り下げ」、終わりが近い・終わった掲載なら「再申請」を出す。
/// 「変更の申請」「運営とのやりとり」(未読の印つき)はいつも出す。
class ListingTile extends StatelessWidget {
  const ListingTile({
    super.key,
    required this.event,
    required this.onEditSchedule,
    required this.onContact,
    required this.onWithdraw,
    required this.onResubmit,
    required this.onThread,
    this.threadUnread = false,
    this.now,
  });

  final Event event;
  final VoidCallback onEditSchedule;
  final VoidCallback onContact;
  final VoidCallback onWithdraw;
  final VoidCallback onResubmit;

  /// 「運営とのやりとり」(このイベントのスレッドを開く)。
  final VoidCallback onThread;

  /// このイベントのスレッドに未読があるか(赤い点を出す)。
  final bool threadUnread;

  static const String threadLabel = '運営とのやりとり';

  /// 「変更の申請」(変更の申請シートを開く)。
  static const String contactLabel = '変更の申請';

  /// 「今日」の基準(テスト用)。省略時は現在時刻。
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = now ?? DateTime.now();
    final status = listingStatusOf(event, today);
    final active = status == ListingStatus.published;
    final notice = expiryNoticeOf(event, today);
    final hours = hoursText(event.hours);
    // 隔週土曜(次回 12月20日(土))。期間中毎日なら出さない。
    final recurrence = recurrenceSummary(event, today);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: active
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                status.label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: active ? scheme.onPrimaryContainer : scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              event.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              formatEventPeriod(
                event.startDate,
                event.endDate,
                startHasTime: event.startHasTime,
                endHasTime: event.endHasTime,
              ),
              style: theme.textTheme.bodySmall,
            ),
            if (recurrence != null)
              Text(recurrence, style: theme.textTheme.bodySmall),
            if (hours != null) Text(hours, style: theme.textTheme.bodySmall),
            if (notice != null) ...[
              const SizedBox(height: 4),
              Text(
                notice,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              children: [
                if (active)
                  TextButton.icon(
                    onPressed: onEditSchedule,
                    icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                    label: const Text('日程・お休みを変更'),
                  ),
                TextButton.icon(
                  onPressed: onContact,
                  icon: const Icon(Icons.support_agent_outlined, size: 18),
                  label: const Text(contactLabel),
                ),
                TextButton.icon(
                  onPressed: onThread,
                  icon: const Icon(Icons.forum_outlined, size: 18),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(threadLabel),
                      if (threadUnread) ...[
                        const SizedBox(width: 4),
                        const UnreadDot(),
                      ],
                    ],
                  ),
                ),
                if (canResubmit(event, today))
                  TextButton.icon(
                    onPressed: onResubmit,
                    icon: const Icon(Icons.replay_outlined, size: 18),
                    label: const Text('再申請'),
                  ),
                if (active)
                  TextButton.icon(
                    onPressed: onWithdraw,
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    icon: const Icon(Icons.visibility_off_outlined, size: 18),
                    label: const Text('取り下げ'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
