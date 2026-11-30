import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/main_navigation_providers.dart';

/// 自分のタブ([tab])が選ばれて表示された瞬間に [onShown] を1回呼ぶラッパ。
///
/// - `selectedTabProvider` が別タブから [tab] に変わったときだけ呼ぶ。
///   rebuild・同じタブの再タップ・全画面の別ルートから戻っただけでは呼ばない。
/// - 最初から [tab] が選ばれていた場合は、初回のフレームで1回呼ぶ。
/// - [onShown] は次のフレームで呼ぶ(build 中の状態変更を避けるため)。
///
/// `TickerMode` では判定しない。`IndexedStack` は非表示の子も `maintainAnimation: true` で
/// 包むため、非表示タブでも `TickerMode.enabled` が true のままになる(Flutter 3.44.2 で確認)。
class TabShownListener extends ConsumerStatefulWidget {
  const TabShownListener({
    super.key,
    required this.tab,
    required this.onShown,
    required this.child,
  });

  final MainTab tab;
  final VoidCallback onShown;
  final Widget child;

  @override
  ConsumerState<TabShownListener> createState() => _TabShownListenerState();
}

class _TabShownListenerState extends ConsumerState<TabShownListener> {
  @override
  void initState() {
    super.initState();
    if (ref.read(selectedTabProvider) == widget.tab) _notifyShown();
  }

  void _notifyShown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShown();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<MainTab>(selectedTabProvider, (previous, next) {
      if (previous != next && next == widget.tab) _notifyShown();
    });
    return widget.child;
  }
}
