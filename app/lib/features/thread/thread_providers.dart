import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import '../../core/storage/prefs_providers.dart';
import '../../core/util/date_codec.dart';
import '../../models/thread.dart';
import '../../repositories/repository_providers.dart';

/// 自分が見られる運営とのやりとりの一覧(`GET /me/threads`。新しい順)。
///
/// 取り直すのは、アプリを開いたとき(最初に watch されたとき)・「イベント掲載」/「掲載管理」タブに
/// 切り替えたとき・ほかのアプリから戻ったとき(`ThreadsRefresher`)と、スレッド画面で取り直したとき。
/// リアルタイムにはしない(spec C4)。ゲストが変わると取り直す。失敗したら空(未読の印を出さない)。
final threadsProvider = FutureProvider<List<ThreadSummary>>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return const [];
  final repository = ref.watch(threadRepositoryProvider);
  try {
    return await repository.list();
  } on Object {
    return const [];
  }
});

/// スレッドごとの「最後に見た日時」(端末内。threadId → 日時)。ゲストが変わると読み直す。
class ThreadLastSeenNotifier extends Notifier<Map<String, DateTime>> {
  @override
  Map<String, DateTime> build() {
    ref.watch(currentUserIdProvider);
    return {
      for (final e in ref.read(localPrefsProvider).threadLastSeen.entries)
        e.key: ?parseDateTime(e.value),
    };
  }

  /// [threadId] を [at] まで見たことにする。今より古い日時では戻さない。
  Future<void> markSeen(String threadId, DateTime at) async {
    final current = state[threadId];
    if (current != null && !at.isAfter(current)) return;
    final next = {...state, threadId: at};
    state = next;
    await ref.read(localPrefsProvider).setThreadLastSeen({
      for (final e in next.entries) e.key: toApiDateTime(e.value)!,
    });
  }
}

final threadLastSeenProvider =
    NotifierProvider<ThreadLastSeenNotifier, Map<String, DateTime>>(
      ThreadLastSeenNotifier.new,
    );

/// 未読か: 運営・システムの最後のメッセージが、この端末で最後に見た日時より新しい。
///
/// 申請を受け付けた知らせ(システム)は、サーバーが申請の日時(`createdAt`)と同じ時刻で書く。
/// 自分で送った申請の受付の知らせで未読の印が付かないよう、`lastOperatorMessageAt` が
/// `createdAt` と同じ(=受付の知らせのあと運営から何も来ていない)スレッドは未読にしない。
/// 端末の時計のずれに左右されないよう、「最後に見た日時」にはサーバーのメッセージの日時を保存する。
bool isThreadUnread(ThreadSummary thread, DateTime? lastSeen) {
  final last = thread.lastOperatorMessageAt;
  if (last == null) return false;
  final created = thread.createdAt;
  if (created != null && last.isAtSameMomentAs(created)) return false;
  return lastSeen == null || last.isAfter(lastSeen);
}

/// 未読のスレッドの ID。
final unreadThreadIdsProvider = Provider<Set<String>>((ref) {
  final threads = ref.watch(threadsProvider).valueOrNull ?? const [];
  final lastSeen = ref.watch(threadLastSeenProvider);
  return {
    for (final t in threads)
      if (isThreadUnread(t, lastSeen[t.threadId])) t.threadId,
  };
});

/// 「イベント掲載」タブの赤い点: 未読のスレッドが1つでもある。
final hasUnreadSubmitTabProvider = Provider<bool>(
  (ref) => ref.watch(unreadThreadIdsProvider).isNotEmpty,
);

/// 「掲載管理」タブの赤い点: 掲載したイベントの(`eventId` のある)スレッドに未読がある。
final hasUnreadListingsTabProvider = Provider<bool>((ref) {
  final unread = ref.watch(unreadThreadIdsProvider);
  if (unread.isEmpty) return false;
  final threads = ref.watch(threadsProvider).valueOrNull ?? const [];
  return threads.any((t) => t.eventId != null && unread.contains(t.threadId));
});

/// そのイベントのスレッド(`eventId` が一致するもの)。見つからなければ null。
final threadForEventProvider = Provider.family<ThreadSummary?, String>((
  ref,
  eventId,
) {
  final threads = ref.watch(threadsProvider).valueOrNull ?? const [];
  for (final t in threads) {
    if (t.eventId == eventId) return t;
  }
  return null;
});

/// threadId で一覧から探す(スレッド画面の見出しの状態に使う)。見つからなければ null。
final threadSummaryProvider = Provider.family<ThreadSummary?, String>((
  ref,
  threadId,
) {
  final threads = ref.watch(threadsProvider).valueOrNull ?? const [];
  for (final t in threads) {
    if (t.threadId == threadId) return t;
  }
  return null;
});
