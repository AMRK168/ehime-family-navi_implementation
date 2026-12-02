import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../../services/fuzzy_search_service.dart';
import '../bulletin/event_detail_screen.dart';
import '../widgets/event_filter_sort_widget.dart';

/// キーワード検索画面（一覧検索と統合済み）
/// テキスト検索＋キーワードチップ＋ジャンル絞り込み＋フィルター＋並び替え対応。
/// 検索結果は二段組みグリッド表示。
class KeywordSearchScreen extends ConsumerStatefulWidget {
  const KeywordSearchScreen({super.key});

  @override
  ConsumerState<KeywordSearchScreen> createState() =>
      _KeywordSearchScreenState();
}

class _KeywordSearchScreenState extends ConsumerState<KeywordSearchScreen> {
  /// テキスト検索コントローラー
  final _searchController = TextEditingController();

  /// スクロールコントローラー（ページネーション用）
  final _scrollController = ScrollController();

  /// 検索用キーワードチップ一覧（ジャンルを統合）
  static const _keywords = ['アウトドア', 'インドア', '芸術', '体験イベント', 'アトラクション', '子連れ'];

  /// 選択中のキーワードチップ
  final Set<String> _selectedKeywords = {};

  /// テキスト検索文字列
  String _searchText = '';

  /// ページネーション: 現在表示中の件数
  int _displayCount = 10;
  static const _pageSize = 10;

  /// フィルター＋並び替え状態
  EventFilter _currentFilter = EventFilter.all;
  EventSortOption _currentSort = EventSortOption.dateAsc;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 50) {
      setState(() => _displayCount += _pageSize);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(eventsProvider);
    final reservedIds = ref.watch(reservedEventIdsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('キーワード検索')),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE8FF), Color(0xFFFFF0F5), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.4, 1.0],
          ),
        ),
        child: Column(
          children: [
            // テキスト検索フィールド + 並び替えアイコン
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'イベント名・カテゴリで検索',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _searchText = value.trim();
                          _displayCount = _pageSize;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  // 並び替えアイコンボタン
                  PopupMenuButton<EventSortOption>(
                    icon: const Icon(Icons.sort),
                    tooltip: '並び替え',
                    onSelected: (value) {
                      setState(() => _currentSort = value);
                    },
                    itemBuilder: (_) => EventSortOption.values.map((option) {
                      return PopupMenuItem(
                        value: option,
                        child: Row(
                          children: [
                            if (_currentSort == option)
                              const Icon(Icons.check, size: 16)
                            else
                              const SizedBox(width: 16),
                            const SizedBox(width: 8),
                            Text(_sortLabel(option)),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            // キーワードチップ横一列（スワイプで出す）
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _keywords.map((keyword) {
                    final isSelected = _selectedKeywords.contains(keyword);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          keyword,
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: isSelected,
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedKeywords.add(keyword);
                            } else {
                              _selectedKeywords.remove(keyword);
                            }
                            _displayCount = _pageSize;
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 4),
            // フィルターチップのみ（並び替えは検索バー横に移動済み）
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: EventFilter.values.map((filter) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(
                          _filterLabel(filter),
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: _currentFilter == filter,
                        onSelected: (selected) {
                          setState(() {
                            _currentFilter = selected
                                ? filter
                                : EventFilter.all;
                            _displayCount = _pageSize;
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const Divider(height: 1),
            // 検索結果グリッド
            Expanded(
              child: eventsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text('エラー: $error')),
                data: (events) {
                  // テキスト＋キーワード＋ジャンルでフィルタ
                  var filtered = _filterEvents(events);
                  // 予約状態フィルター適用
                  filtered = applyEventFilter(
                    events: filtered,
                    reservedIds: reservedIds,
                    filter: _currentFilter,
                  );
                  // 並び替え適用
                  filtered = applyEventSort(
                    events: filtered,
                    sortOption: _currentSort,
                  );

                  if (filtered.isEmpty) {
                    return const Center(child: Text('該当するイベントがありません'));
                  }
                  final displayEvents = filtered.take(_displayCount).toList();
                  return GridView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.8,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                    itemCount: displayEvents.length,
                    itemBuilder: (context, index) {
                      final event = displayEvents[index];
                      final isReserved = reservedIds.contains(event.id);
                      return _buildEventGridItem(context, event, isReserved);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// テキスト検索＋キーワード絞り込み（曖昧検索対応）
  List<Event> _filterEvents(List<Event> events) {
    var result = events;

    // キーワードチップ絞り込み
    if (_selectedKeywords.isNotEmpty) {
      result = result.where((event) {
        return _selectedKeywords.any(
          (keyword) =>
              FuzzySearchService.matches(event.category, keyword) ||
              FuzzySearchService.matches(event.title, keyword),
        );
      }).toList();
    }

    // テキスト検索（曖昧: ひらがな/カタカナ/ローマ字対応）
    if (_searchText.isNotEmpty) {
      result = result.where((event) {
        return FuzzySearchService.matches(event.title, _searchText) ||
            FuzzySearchService.matches(event.category, _searchText);
      }).toList();
    }

    return result;
  }

  /// グリッドアイテムWidget
  Widget _buildEventGridItem(
    BuildContext context,
    Event event,
    bool isReserved,
  ) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => EventDetailScreen(event: event)),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 画像プレースホルダー
            Expanded(
              child: Container(
                color: _categoryColor(event.category).withValues(alpha: 0.15),
                child: Center(
                  child: Icon(
                    _categoryIcon(event.category),
                    size: 40,
                    color: _categoryColor(event.category),
                  ),
                ),
              ),
            ),
            // イベント名 + バッジ
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  EventStatusBadge(
                    isReserved: isReserved,
                    requiresReservation: event.requiresReservation,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// フィルターラベルを返す
  String _filterLabel(EventFilter filter) {
    switch (filter) {
      case EventFilter.all:
        return '全て';
      case EventFilter.reserved:
        return '予約済み';
      case EventFilter.unreserved:
        return '未予約';
      case EventFilter.noReservation:
        return '予約不要';
    }
  }

  /// 並び替えラベルを返す
  String _sortLabel(EventSortOption sort) {
    switch (sort) {
      case EventSortOption.dateAsc:
        return '日付順（近い順）';
      case EventSortOption.dateDesc:
        return '日付順（遠い順）';
      case EventSortOption.category:
        return 'カテゴリ順';
      case EventSortOption.title:
        return '名前順';
    }
  }

  Color _categoryColor(String category) {
    switch (category) {
      case 'アウトドア':
        return const Color(0xFF4CAF50);
      case 'インドア':
        return const Color(0xFF2196F3);
      case '芸術':
        return const Color(0xFF9C27B0);
      case '体験イベント':
        return const Color(0xFFFF9800);
      case 'アトラクション':
        return const Color(0xFFE91E63);
      default:
        return Colors.grey;
    }
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'アウトドア':
        return Icons.park;
      case 'インドア':
        return Icons.home;
      case '芸術':
        return Icons.palette;
      case '体験イベント':
        return Icons.celebration;
      case 'アトラクション':
        return Icons.attractions;
      default:
        return Icons.event;
    }
  }
}
