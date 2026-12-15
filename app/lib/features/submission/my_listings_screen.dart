import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/event.dart';
import '../common/widgets/async_value_view.dart';
import '../thread/thread_providers.dart';
import 'listing_actions.dart';
import 'listing_request_sheet.dart';
import 'listings_providers.dart';
import 'schedule_edit_sheet.dart';
import 'widgets/listing_tile.dart';

/// S-11 掲載管理(タブ画面。この端末が事業者のときだけ出る)。
class MyListingsScreen extends ConsumerWidget {
  const MyListingsScreen({super.key});

  /// 画面の上に出す案内。
  static const String headerNote =
      '料金・タイトル・場所・説明などの変更は『変更の申請』から。相談や質問、運営からの返事は『運営とのやりとり』です';

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(myListingsProvider);
    try {
      await ref.read(myListingsProvider.future);
    } on Object {
      // エラーは一覧側の表示に任せる。
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final unread = ref.watch(unreadThreadIdsProvider);
    // 事業者の権限が外れていたら(403)、権限を取り直してタブを隠す。
    ref.listen(myListingsProvider, (previous, next) {
      if (next.hasError && isNotBusiness(next.error)) {
        revokeBusiness(
          ProviderScope.containerOf(context),
          ScaffoldMessenger.of(context),
        );
      }
    });
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('掲載管理', style: theme.textTheme.headlineSmall),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(headerNote, style: theme.textTheme.bodySmall),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _refresh(ref),
                child: AsyncValueView<List<Event>>(
                  value: ref.watch(myListingsProvider),
                  onRetry: () => ref.invalidate(myListingsProvider),
                  emptyMessage: '掲載中のイベントはありません',
                  emptyIcon: Icons.event_note_outlined,
                  data: (events) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      for (final e in events)
                        ListingTile(
                          event: e,
                          onEditSchedule: () =>
                              ScheduleEditSheet.show(context, e),
                          onContact: () =>
                              ListingRequestSheet.show(context, ref, e),
                          onWithdraw: () => confirmWithdraw(context, ref, e),
                          onResubmit: () => startResubmit(ref, e),
                          onThread: () => openEventThread(context, ref, e),
                          threadUnread: unread.contains(
                            ref.watch(threadForEventProvider(e.eventId))
                                ?.threadId,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
