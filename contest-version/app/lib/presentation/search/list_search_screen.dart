import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../bulletin/event_detail_screen.dart';

/// 一覧から探す画面
/// 全イベント一覧をテキスト検索＋ジャンル絞り込みで表示する。
/// 5件ずつのページネーション（スクロール末端で追加ロード）を実装。
/// 検索結果は二段組みグリッド表示で表示する。
class ListSearchScreen extends ConsumerStatefulWidget {
  const ListSearchScreen({super.key});

  @override
  ConsumerState<ListSearchScreen> createState() => _ListSearchScreenState();
}

class _ListSearchScreenState extends ConsumerState<ListSearchScreen> {
  /// テキスト検索コントローラー
  final _searchController = TextEditingController();

  /// スクロールコントローラー（ページネーション用）
  final _scrollController = ScrollController();

  /// ジャンル絞り込み用カテゴリ一覧（null=全ジャンル）
  static const _categories = [
    'アウトドア',
    'インドア',
    '芸術',
    '体験イベント',
    'アトラクション',
  ];

  /// 選択中のジャンル（null=全ジャンル）
  String? _selectedCategory;

  /// 検索テキスト
  String _searchText = '';

  /// 現在表示中の件数（ページネーション）
  int _displayCount = 5;

  /// 1ページあたりの表示件数
  static const _pageSize = 5;

  @override
  void initState() {
    super.initState();
    // スクロール末端検出でページネーション
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// スクロール末端で追加ロード
  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 50) {
      setState(() {
        _displayCount += _pageSize;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // イベント一覧を取得
    final eventsAsync = ref.watch(eventsProvider);
    // 予約済みイベントIDセットを監視
    final reservedIds = ref.watch(reservedEventIdsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('一覧から探す')),
      body: Column(
        children: [
          // テキスト検索フィールド
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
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
                  // 検索条件変更時はページネーションリセット
                  _displayCount = _pageSize;
                });
              },
            ),
          ),
          // ジャンル絞り込みドロップダウン
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                const Text('ジャンル: '),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<String?>(
                    value: _selectedCategory,
                    isExpanded: true,
                    hint: const Text('全ジャンル'),
                    items: [
                      // 全ジャンル（null）
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('全ジャンル'),
                      ),
                      // カテゴリ一覧
                      ..._categories.map((category) {
                        return DropdownMenuItem<String?>(
                          value: category,
                          child: Text(category),
                        );
                      }),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedCategory = value;
                        // ジャンル変更時はページネーションリセット
                        _displayCount = _pageSize;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // 検索結果グリッド
          Expanded(
            child: eventsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(child: Text('エラー: $error')),
              data: (events) {
                // フィルタリング
                final filtered = _filterEvents(events);
                if (filtered.isEmpty) {
                  return const Center(
                    child: Text('該当するイベントがありません'),
                  );
                }
                // ページネーション: 表示件数分だけ切り出し
                final displayEvents = filtered.take(_displayCount).toList();
                // 二段組みグリッド表示
                return GridView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.85,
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
    );
  }

  /// テキスト検索＋ジャンル絞り込みでイベントをフィルタする
  List<Event> _filterEvents(List<Event> events) {
    var result = events;

    // ジャンル絞り込み
    if (_selectedCategory != null) {
      result = result
          .where((event) => event.category == _selectedCategory)
          .toList();
    }

    // テキスト検索（titleまたはcategoryに部分一致）
    if (_searchText.isNotEmpty) {
      result = result.where((event) {
        return event.title.contains(_searchText) ||
            event.category.contains(_searchText);
      }).toList();
    }

    return result;
  }

  /// グリッドアイテムWidget（カテゴリ色背景 + アイコン + イベント名）
  Widget _buildEventGridItem(BuildContext context, Event event, bool isReserved) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          // イベント詳細画面へ遷移
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => EventDetailScreen(event: event)),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 画像プレースホルダー（カテゴリアイコン）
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
            // イベント名 + 予約済バッジ + 予約不要ラベル
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (isReserved)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text('予約済', style: TextStyle(fontSize: 10, color: Colors.green, fontWeight: FontWeight.bold)),
                    ),
                  // 項目9: 予約不要ラベル表示
                  if (!event.requiresReservation)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('予約不要', style: TextStyle(fontSize: 9, color: Colors.grey.shade700)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// カテゴリに応じた色を返すヘルパーメソッド
  Color _categoryColor(String category) {
    switch (category) {
      case 'アウトドア': return const Color(0xFF4CAF50);
      case 'インドア': return const Color(0xFF2196F3);
      case '芸術': return const Color(0xFF9C27B0);
      case '体験イベント': return const Color(0xFFFF9800);
      case 'アトラクション': return const Color(0xFFE91E63);
      default: return Colors.grey;
    }
  }

  /// カテゴリに応じたアイコンを返すヘルパーメソッド
  IconData _categoryIcon(String category) {
    switch (category) {
      case 'アウトドア': return Icons.park;
      case 'インドア': return Icons.home;
      case '芸術': return Icons.palette;
      case '体験イベント': return Icons.celebration;
      case 'アトラクション': return Icons.attractions;
      default: return Icons.event;
    }
  }
}
