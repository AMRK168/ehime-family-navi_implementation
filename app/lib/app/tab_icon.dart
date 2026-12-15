import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/thread/thread_providers.dart';
import 'main_navigation_providers.dart';

/// 下のタブのアイコン。運営とのやりとりに未読があれば、
/// 「イベント掲載」「掲載管理」のアイコンに赤い点(ラベルなしの [Badge])を付ける。
class TabIcon extends ConsumerWidget {
  const TabIcon({super.key, required this.tab, this.selected = false});

  final MainTab tab;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = switch (tab) {
      MainTab.submit => ref.watch(hasUnreadSubmitTabProvider),
      MainTab.listings => ref.watch(hasUnreadListingsTabProvider),
      _ => false,
    };
    return Badge(
      isLabelVisible: unread,
      smallSize: 8,
      child: Icon(selected ? tab.selectedIcon : tab.icon),
    );
  }
}
