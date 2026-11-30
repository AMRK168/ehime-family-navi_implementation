import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/analytics/analytics_events.dart';
import '../../models/event.dart';
import '../common/widgets/async_value_view.dart';
import '../search/recommend_search_screen.dart';
import 'home_providers.dart';
import 'widgets/guide_card.dart';
import 'widgets/home_section_header.dart';
import 'widgets/recommend_carousel.dart';
import 'widgets/search_grid.dart';

/// S-01 ホーム(検索ハブ)。AppBar と `screen_view` は `MainNavigation` が持つ。
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(homeRecommendProvider);
    try {
      await ref.read(homeRecommendProvider.future);
    } on Object {
      // 失敗はオススメ新着の欄にエラー表示と再試行が出る。
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final recommend = ref.watch(homeRecommendProvider);

    return DecoratedBox(
      decoration: BoxDecoration(gradient: isLight ? AppTheme.bgGradient : null),
      child: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            HomeSectionHeader(
              icon: Icons.auto_awesome,
              title: 'オススメ新着',
              trailing: TextButton(
                onPressed: () =>
                    AppRouter.push(context, const RecommendSearchScreen()),
                child: const Text('もっと見る →'),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 120),
              child: AsyncValueView<List<Event>>(
                value: recommend,
                onRetry: () => ref.invalidate(homeRecommendProvider),
                emptyMessage: 'いまはオススメのイベントがありません',
                data: (events) => RecommendCarousel(
                  events: events,
                  via: AnalyticsVia.homeNew,
                ),
              ),
            ),
            const HomeSectionHeader(
              icon: Icons.explore_outlined,
              title: 'どうやって探す?',
            ),
            const SearchGrid(),
            const SizedBox(height: 8),
            const GuideCard(),
          ],
        ),
      ),
    );
  }
}
