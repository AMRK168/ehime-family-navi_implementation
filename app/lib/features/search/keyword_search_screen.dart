import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import 'search_providers.dart';
import 'widgets/keyword_chips.dart';
import 'widgets/keyword_search_field.dart';
import 'widgets/search_result_list.dart';

/// S-02 キーワード検索。絞り込みはサーバー側。ここでは条件を組み立てて結果を並べるだけ。
class KeywordSearchScreen extends ConsumerStatefulWidget {
  const KeywordSearchScreen({super.key});

  @override
  ConsumerState<KeywordSearchScreen> createState() =>
      _KeywordSearchScreenState();
}

class _KeywordSearchScreenState extends ConsumerState<KeywordSearchScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.keywordSearch,
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  KeywordSearchNotifier get _notifier =>
      ref.read(keywordSearchProvider.notifier);

  /// キーワード系チップ: 入力欄に反映して検索する(解除は空にする)。
  void _onKeywordChip(String? keyword) {
    _controller.text = keyword ?? '';
    _notifier.setKeyword(keyword);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(keywordSearchProvider);
    final query = state.query;
    final results = ref.watch(searchResultsProvider(query));

    return Scaffold(
      appBar: AppBar(title: const Text('キーワード検索')),
      body: Column(
        children: [
          const SizedBox(height: 8),
          KeywordSearchField(
            controller: _controller,
            onSearch: _notifier.setKeyword,
          ),
          const SizedBox(height: 10),
          KeywordChips(
            selectedCategory: state.category,
            selectedKeyword: state.keyword,
            onCategoryChanged: _notifier.setCategory,
            onKeywordChanged: _onKeywordChip,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: SearchResultList(
              value: results,
              via: AnalyticsVia.keyword,
              onLoadMore: () =>
                  ref.read(searchResultsProvider(query).notifier).loadMore(),
              onRetry: () => ref.invalidate(searchResultsProvider(query)),
            ),
          ),
        ],
      ),
    );
  }
}
