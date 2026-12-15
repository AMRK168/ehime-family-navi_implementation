import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics/analytics_events.dart';
import '../core/analytics/analytics_service.dart';
import '../core/share/shared_link_providers.dart';
import '../features/home/home_screen.dart';
import '../features/locked/group_locked_screen.dart';
import '../features/locked/localens_locked_screen.dart';
import '../features/schedule/schedule_screen.dart';
import '../features/submission/event_submit_screen.dart';
import '../features/submission/my_listings_screen.dart';
import '../features/thread/threads_refresher.dart';
import 'main_navigation_providers.dart';
import 'router.dart';
import 'tab_icon.dart';

/// タブシェル。5タブ(+事業者のときは「掲載管理」)を IndexedStack で保持する。
/// AppBar はホームタブのときだけここで表示する(各タブ画面は AppBar を持たない)。
/// `screen_view` はタブ切替時にここで記録する。
/// 運営とのやりとりの未読の印はタブのアイコン([TabIcon])、取り直しは [ThreadsRefresher] が受け持つ。
class MainNavigation extends ConsumerStatefulWidget {
  const MainNavigation({super.key});

  @override
  ConsumerState<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends ConsumerState<MainNavigation> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _logScreenView(ref.read(selectedTabProvider));
      // 共有リンクで開かれたときは、そのイベントの詳細へ進む。
      final sharedEventId = ref.read(pendingSharedEventProvider.notifier).consume();
      if (sharedEventId != null) {
        AppRouter.openEventDetail(context, eventId: sharedEventId, via: AnalyticsVia.share);
      }
    });
  }

  void _logScreenView(MainTab tab) {
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: tab.screenId,
    });
  }

  Widget _screenFor(MainTab tab) => switch (tab) {
    MainTab.home => const HomeScreen(),
    MainTab.schedule => const ScheduleScreen(),
    MainTab.group => const GroupLockedScreen(),
    MainTab.localens => const LocaLensLockedScreen(),
    MainTab.submit => const EventSubmitScreen(),
    MainTab.listings => const MyListingsScreen(),
  };

  @override
  Widget build(BuildContext context) {
    final tabs = ref.watch(mainTabsProvider);
    final selected = ref.watch(selectedTabProvider);

    ref.listen<MainTab>(selectedTabProvider, (previous, next) {
      if (previous != next) _logScreenView(next);
    });
    // 掲載管理タブが消えたとき(事業者の権限が外れた)に、選択中だったらホームへ戻す。
    ref.listen<List<MainTab>>(mainTabsProvider, (previous, next) {
      if (!next.contains(ref.read(selectedTabProvider))) {
        ref.read(selectedTabProvider.notifier).select(MainTab.home);
      }
    });

    final foundIndex = tabs.indexOf(selected);
    final index = foundIndex < 0 ? 0 : foundIndex;

    return Scaffold(
      appBar: tabs[index] == MainTab.home
          ? AppBar(
              title: const Text('えひめファミリーナビ'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: '設定',
                  onPressed: () => AppRouter.openSettings(context),
                ),
              ],
            )
          : null,
      body: ThreadsRefresher(
        child: IndexedStack(
          index: index,
          children: [
            for (final tab in tabs)
              KeyedSubtree(key: ValueKey(tab), child: _screenFor(tab)),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) =>
            ref.read(selectedTabProvider.notifier).select(tabs[i]),
        destinations: [
          for (final tab in tabs)
            NavigationDestination(
              icon: TabIcon(tab: tab),
              selectedIcon: TabIcon(tab: tab, selected: true),
              label: tab.label,
            ),
        ],
      ),
    );
  }
}
