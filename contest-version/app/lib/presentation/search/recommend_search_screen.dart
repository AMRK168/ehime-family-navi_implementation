import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../bulletin/event_detail_screen.dart';

/// おすすめ検索画面
/// キーワードを選択→予約履歴に基づいてAIがおすすめを1件大きく表示。
/// リロードボタンで別のおすすめを表示する。
class RecommendSearchScreen extends ConsumerStatefulWidget {
  const RecommendSearchScreen({super.key});

  @override
  ConsumerState<RecommendSearchScreen> createState() =>
      _RecommendSearchScreenState();
}

class _RecommendSearchScreenState extends ConsumerState<RecommendSearchScreen> {
  /// おすすめキーワード候補
  static const _keywords = [
    'ファミリー向け',
    'アウトドア',
    'インドア',
    '体験イベント',
    'アトラクション',
    '芸術',
  ];

  /// 選択中のキーワード
  String? _selectedKeyword;

  /// 現在のおすすめイベント
  Event? _recommendedEvent;

  /// ランダム生成器
  final _random = Random();

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(eventsProvider);
    final reservedIds = ref.watch(reservedEventIdsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('おすすめ検索'), centerTitle: true),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE8FF), Color(0xFFFFF0F5), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.4, 1.0],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ステップ1: キーワード選択（2列3行の大きなブロック表示）
              Text(
                'キーワードを選んでください',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.2,
                children: _keywords.map((keyword) {
                  final isSelected = _selectedKeyword == keyword;
                  return Material(
                    borderRadius: BorderRadius.circular(12),
                    color: isSelected
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Colors.grey.shade100,
                    elevation: isSelected ? 2 : 0,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() {
                          _selectedKeyword = isSelected ? null : keyword;
                          _recommendedEvent = null;
                        });
                        if (!isSelected) {
                          _generateRecommendation(eventsAsync, reservedIds);
                        }
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey.shade300,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            keyword,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.grey.shade700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),

              // ステップ2: おすすめ表示
              if (_selectedKeyword != null) ...[
                Row(
                  children: [
                    const Icon(Icons.auto_awesome, color: Colors.amber),
                    const SizedBox(width: 8),
                    Text(
                      'あなたへのおすすめ',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    // リロードボタン
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: '別のおすすめを表示',
                      onPressed: () {
                        _generateRecommendation(eventsAsync, reservedIds);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // おすすめイベント大きく表示
                Expanded(
                  child: _recommendedEvent != null
                      ? _buildRecommendCard(context, _recommendedEvent!)
                      : eventsAsync.when(
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
                          error: (e, _) => Center(child: Text('エラー: $e')),
                          data: (_) => const Center(
                            child: Text(
                              '該当するおすすめがありません',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                        ),
                ),
              ] else
                const Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lightbulb_outline,
                          size: 64,
                          color: Colors.amber,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'キーワードを選ぶとAIがおすすめを提案します',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// おすすめイベントを生成する
  /// キーワードと予約履歴に基づいてフィルタリングし、ランダムに1件選ぶ
  void _generateRecommendation(
    AsyncValue<List<Event>> eventsAsync,
    Set<String> reservedIds,
  ) {
    eventsAsync.whenData((events) {
      // キーワードでフィルタ（カテゴリorタイトルに含まれる）
      var candidates = events.where((e) {
        if (_selectedKeyword == 'ファミリー向け') return true; // 全件対象
        return e.category.contains(_selectedKeyword!) ||
            e.title.contains(_selectedKeyword!);
      }).toList();

      // 予約済みイベントは除外して優先的に未予約を提案
      final unreserved = candidates
          .where((e) => !reservedIds.contains(e.id))
          .toList();
      if (unreserved.isNotEmpty) {
        candidates = unreserved;
      }

      if (candidates.isNotEmpty) {
        setState(() {
          _recommendedEvent = candidates[_random.nextInt(candidates.length)];
        });
      } else {
        setState(() => _recommendedEvent = null);
      }
    });
  }

  /// おすすめイベントを大きいカードで表示
  Widget _buildRecommendCard(BuildContext context, Event event) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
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
              flex: 3,
              child: Container(
                decoration: BoxDecoration(
                  color: _categoryColor(event.category).withValues(alpha: 0.15),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                ),
                child: Center(
                  child: Icon(
                    _categoryIcon(event.category),
                    size: 80,
                    color: _categoryColor(event.category),
                  ),
                ),
              ),
            ),
            // 情報セクション
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_today,
                            size: 16,
                            color: Colors.grey.shade600,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${event.dateTime.year}年${event.dateTime.month}月${event.dateTime.day}日',
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.category,
                            size: 16,
                            color: Colors.grey.shade600,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            event.category,
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'タップして詳細を見る',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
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
