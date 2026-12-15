import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/main_navigation_providers.dart';
import 'thread_providers.dart';

/// 未読の確認のために、運営とのやりとりの一覧(`threadsProvider`)を取り直すきっかけを集めたラッパ(spec C4)。
///
/// - アプリを開いたとき: タブのアイコンが `threadsProvider` を watch した時点で1回取得する(ここでは何もしない)。
/// - 「イベント掲載」「掲載管理」タブに切り替えたとき。
/// - ほかのアプリ・タブから戻ったとき(`AppLifecycleState.resumed`)。
///
/// 定期的な取り直しはしない(スレッド画面を開いている間だけ10分ごと)。
class ThreadsRefresher extends ConsumerStatefulWidget {
  const ThreadsRefresher({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ThreadsRefresher> createState() => _ThreadsRefresherState();
}

class _ThreadsRefresherState extends ConsumerState<ThreadsRefresher> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(threadsProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<MainTab>(selectedTabProvider, (previous, next) {
      if (previous != next &&
          (next == MainTab.submit || next == MainTab.listings)) {
        ref.invalidate(threadsProvider);
      }
    });
    return widget.child;
  }
}
