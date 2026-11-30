import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../models/event.dart';
import '../common/widgets/async_value_view.dart';
import '../common/widgets/event_card.dart';
import 'search_providers.dart';

/// S-04 おすすめ検索。`recommend(limit: 30)` の一覧(個人情報は使わない推薦)。
class RecommendSearchScreen extends ConsumerStatefulWidget {
  const RecommendSearchScreen({super.key});

  @override
  ConsumerState<RecommendSearchScreen> createState() =>
      _RecommendSearchScreenState();
}

class _RecommendSearchScreenState extends ConsumerState<RecommendSearchScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.recommendSearch,
    });
  }

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(recommendListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('おすすめのイベント')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(recommendListProvider);
          try {
            await ref.read(recommendListProvider.future);
          } on Object {
            // 失敗は画面のエラー表示に出る。
          }
        },
        child: AsyncValueView<List<Event>>(
          value: events,
          onRetry: () => ref.invalidate(recommendListProvider),
          emptyMessage: 'いまはおすすめのイベントがありません',
          emptyIcon: Icons.auto_awesome,
          data: (list) => ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 4, bottom: 24),
            itemCount: list.length,
            itemBuilder: (context, i) =>
                EventCard(event: list[i], via: AnalyticsVia.recommend),
          ),
        ),
      ),
    );
  }
}
