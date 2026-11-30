import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../common/format/date_format.dart';
import 'search_providers.dart';
import 'widgets/date_range_calendar.dart';
import 'widgets/search_result_list.dart';

/// S-05 日付検索。選んだ日付/期間を `dateFrom/dateTo` としてサーバーに渡す。
/// カレンダーは結果一覧と同じスクロールに入れる(小さい画面・横向きでもあふれない)。
class DateSearchScreen extends ConsumerStatefulWidget {
  const DateSearchScreen({super.key});

  @override
  ConsumerState<DateSearchScreen> createState() => _DateSearchScreenState();
}

class _DateSearchScreenState extends ConsumerState<DateSearchScreen> {
  /// 選択前後でスクロールの親が変わっても、カレンダーの表示月を保つ。
  final GlobalKey _calendarKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.dateSearch,
    });
  }

  String _label(DateRange range) => range.isSingleDay
      ? formatDateJa(range.from)
      : '${formatDateJa(range.from)} 〜 ${formatDateJa(range.to)}';

  Widget _header(DateRange? range) {
    final notifier = ref.read(dateRangeProvider.notifier);
    return Column(
      children: [
        DateRangeCalendar(
          key: _calendarKey,
          range: range,
          onSelected: notifier.select,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  range == null
                      ? '日付をタップしてください(続けて別の日をタップすると期間になります)'
                      : _label(range),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              if (range != null)
                TextButton(onPressed: notifier.clear, child: const Text('クリア')),
            ],
          ),
        ),
        const Divider(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final range = ref.watch(dateRangeProvider);
    final query = ref.watch(dateQueryProvider);
    final header = _header(range);

    return Scaffold(
      appBar: AppBar(title: const Text('日付で探す')),
      body: query == null
          ? ListView(children: [header])
          : SearchResultList(
              header: header,
              value: ref.watch(searchResultsProvider(query)),
              via: AnalyticsVia.date,
              emptyMessage: 'この日に開催されるイベントは見つかりませんでした',
              onLoadMore: () =>
                  ref.read(searchResultsProvider(query).notifier).loadMore(),
              onRetry: () => ref.invalidate(searchResultsProvider(query)),
            ),
    );
  }
}
