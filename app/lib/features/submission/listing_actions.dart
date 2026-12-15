import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/main_navigation_providers.dart';
import '../../app/router.dart';
import '../../core/api/api_error.dart';
import '../../models/event.dart';
import '../../repositories/repository_providers.dart';
import '../thread/thread_providers.dart';
import 'listings_providers.dart';
import 'submission_providers.dart';

/// 掲載管理の1件に対する操作のうち、シートを使わないもの(取り下げ・運営とのやりとり・再申請)。

/// 取り下げ: 確認ダイアログ → `POST /my-listings/{id}/withdraw` → 一覧を取り直す。
Future<void> confirmWithdraw(
  BuildContext context,
  WidgetRef ref,
  Event event,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('掲載を取り下げますか?'),
      content: const Text('すぐに非公開になり、元に戻せません。もう一度載せるときは再申請してください。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('取り下げる'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(businessRepositoryProvider).withdraw(event.eventId);
    container.invalidate(myListingsProvider);
    messenger.showSnackBar(const SnackBar(content: Text('掲載を取り下げました')));
  } on ApiException catch (e) {
    if (isNotBusiness(e)) {
      revokeBusiness(container, messenger);
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// 見つからなかったときの案内。
const String kThreadNotFoundMessage = 'やりとりが見つかりませんでした';

/// 「運営とのやりとり」: このイベントのスレッド(`eventId` が一致するもの)を開く。
/// 一覧がまだ取れていなければ取り終わるのを待つ。見つからなければ案内を出す。
Future<void> openEventThread(
  BuildContext context,
  WidgetRef ref,
  Event event,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await ref.read(threadsProvider.future);
  if (!context.mounted) return;
  final thread = ref.read(threadForEventProvider(event.eventId));
  if (thread == null) {
    messenger.showSnackBar(
      const SnackBar(content: Text(kThreadNotFoundMessage)),
    );
    return;
  }
  await AppRouter.openThread(
    context,
    threadId: thread.threadId,
    title: thread.title,
  );
}

/// 再申請: 前回の内容をコピーして「イベント掲載」タブへ移る(フォームが内容を受け取る)。
void startResubmit(WidgetRef ref, Event event) {
  ref.read(resubmitSourceProvider.notifier).set(event);
  ref.read(selectedTabProvider.notifier).select(MainTab.submit);
}
