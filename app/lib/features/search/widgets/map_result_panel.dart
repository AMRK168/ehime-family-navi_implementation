import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics_events.dart';
import '../../common/widgets/async_value_view.dart';
import '../../common/widgets/event_card.dart';
import '../search_providers.dart';

/// 地図の下に出す結果一覧。範囲が未指定なら使い方の案内を出す。
class MapResultPanel extends ConsumerWidget {
  const MapResultPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<MapSearchResult?>(
      value: ref.watch(mapSearchResultsProvider),
      onRetry: () => ref.invalidate(mapSearchResultsProvider),
      isEmpty: (r) => r != null && r.events.isEmpty,
      emptyMessage: 'なぞった範囲に、地図上の場所が分かるイベントはありません',
      emptyIcon: Icons.location_off_outlined,
      data: (result) =>
          result == null ? const _Hint() : _ResultList(result: result),
    );
  }
}

class _ResultList extends StatelessWidget {
  const _ResultList({required this.result});

  final MapSearchResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text(
            result.truncated
                ? '範囲内のイベント(多いため一部のみ表示しています)'
                : '範囲内のイベント ${result.events.length}件',
            style: theme.textTheme.bodySmall,
          ),
        ),
        for (final e in result.events)
          EventCard(event: e, via: AnalyticsVia.map),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.gesture, size: 36, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              '地図のピンは、場所が分かる開催前のイベントです。\n'
              '「なぞる」を押して探したい範囲を囲むと、その中のイベントを一覧で表示します。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              '地図が表示されない場合は、APIキーの設定を確認してください。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
