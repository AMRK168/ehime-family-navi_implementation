import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import '../../models/thread.dart';
import '../../repositories/repository_providers.dart';

/// スレッドのメッセージ(古い順)。スレッド画面を閉じたら破棄する。
class ThreadMessagesNotifier
    extends AutoDisposeFamilyAsyncNotifier<List<ThreadMessage>, String> {
  bool _disposed = false;

  @override
  Future<List<ThreadMessage>> build(String arg) {
    ref.onDispose(() => _disposed = true);
    ref.watch(currentUserIdProvider);
    return ref.read(threadRepositoryProvider).messages(arg);
  }

  /// 取り直す(画面を引いたとき・10分ごと)。失敗は state のエラーになる。
  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // エラーは画面の表示に任せる。
    }
  }

  /// メッセージを送り、できたメッセージを末尾に足す。失敗は `ApiException` を投げる(一覧はそのまま)。
  Future<ThreadMessage> send(String body) async {
    final created = await ref.read(threadRepositoryProvider).send(arg, body);
    if (!_disposed) {
      state = AsyncData([...?state.valueOrNull, created]);
    }
    return created;
  }
}

final threadMessagesProvider = AsyncNotifierProvider.autoDispose
    .family<ThreadMessagesNotifier, List<ThreadMessage>, String>(
      ThreadMessagesNotifier.new,
    );
