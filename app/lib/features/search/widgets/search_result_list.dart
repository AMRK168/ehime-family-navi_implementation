import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/widgets/async_value_view.dart';
import '../../common/widgets/event_card.dart';
import '../search_providers.dart';

/// ページング対応のイベント一覧(キーワード検索・日付検索で共有)。
///
/// 末尾の読み込み表示(フッター)が画面に近づいて生成された時点で次ページを取りに行く。
/// 一覧が画面より短いときも、フッターが見えていれば続きを読み込む。
/// 追加取得に失敗したときは一覧を残し、末尾に再試行を出す。
class SearchResultList extends StatelessWidget {
  const SearchResultList({
    super.key,
    required this.value,
    required this.via,
    required this.onLoadMore,
    required this.onRetry,
    this.emptyMessage = '該当するイベントが見つかりませんでした',
    this.header,
  });

  /// 一覧の先頭に一緒にスクロールさせる部品(日付検索のカレンダーなど)。
  /// 小さい画面でも固定領域があふれないよう、一覧と同じスクロールに入れる。
  final Widget? header;

  final AsyncValue<SearchResults> value;

  /// `AnalyticsVia` の値。
  final String via;
  final VoidCallback onLoadMore;
  final VoidCallback onRetry;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final results = value.valueOrNull;
    final header = this.header;
    if (results == null || results.items.isEmpty) {
      // 読み込み中・エラー・0件。`data` は空判定で到達しない。
      final status = AsyncValueView<SearchResults>(
        value: value,
        onRetry: onRetry,
        isEmpty: (r) => r.items.isEmpty,
        emptyMessage: emptyMessage,
        emptyIcon: Icons.search_off,
        data: (_) => const SizedBox.shrink(),
      );
      if (header == null) return status;
      return ListView(
        children: [
          header,
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 200),
            child: status,
          ),
        ],
      );
    }

    final offset = header == null ? 0 : 1;
    final hasFooter = results.hasMore;
    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: offset + results.items.length + (hasFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (header != null && index == 0) return header;
        final itemIndex = index - offset;
        if (itemIndex < results.items.length) {
          return EventCard(event: results.items[itemIndex], via: via);
        }
        final error = results.loadMoreError;
        if (error != null) {
          return _LoadMoreError(message: error, onRetry: onLoadMore);
        }
        return _LoadMoreFooter(onVisible: onLoadMore);
      },
    );
  }
}

/// 末尾の読み込み中表示。生成された(=末尾に近づいた)時点で1回だけ次ページ取得を要求する。
class _LoadMoreFooter extends StatefulWidget {
  const _LoadMoreFooter({required this.onVisible});

  final VoidCallback onVisible;

  @override
  State<_LoadMoreFooter> createState() => _LoadMoreFooterState();
}

class _LoadMoreFooterState extends State<_LoadMoreFooter> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onVisible();
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _LoadMoreError extends StatelessWidget {
  const _LoadMoreError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: onRetry, child: const Text('続きを再読み込み')),
        ],
      ),
    );
  }
}
