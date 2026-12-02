import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/feature_flags.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/models/spot_post.dart';
import '../profile/user_profile_screen.dart';

/// 投稿カードWidget
/// 投稿者のニックネーム、スポット名、テキスト、「行きたい」ボタンを表示する。
/// 横スクロールリスト内でコンパクトに表示するためのカード。
/// 「行きたい」は1回のみ押下可能で、再タップで取り消しできる。
class PostCard extends ConsumerWidget {
  final SpotPost post;

  const PostCard({super.key, required this.post});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 「行きたい」押下済み投稿IDセットを監視
    final wantToGoIds = ref.watch(wantToGoPostIdsProvider);
    final isWantToGo = wantToGoIds.contains(post.postId);

    return Container(
      width: 260,
      margin: const EdgeInsets.only(right: 12),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            // タップでイベント詳細へ遷移（postのeventIdからイベント検索）
            _navigateToEventDetail(context, ref);
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // カテゴリ色背景 + スポット名
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _spotColor(post.spotName).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _spotIcon(post.spotName),
                        size: 14,
                        color: _spotColor(post.spotName),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          post.spotName,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _spotColor(post.spotName),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // ニックネーム + 投稿日時
                Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (FeatureFlags.enableUserProfileView) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => UserProfileScreen(
                                userId: post.postId, // モック: postIdで代用
                                displayName: post.nickname,
                                bio: '',
                              ),
                            ),
                          );
                        }
                      },
                      child: Icon(Icons.person, size: 14, color: Colors.grey.shade600),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      post.nickname,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _formatTimeAgo(post.createdAt),
                      style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // テキスト（100文字以内）
                Expanded(
                  child: Text(
                    post.text,
                    style: const TextStyle(fontSize: 13),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 8),

                // 「行きたい」ボタン + カウント（1回のみ+取り消し対応）
                Row(
                  children: [
                    InkWell(
                      onTap: () => _toggleWantToGo(ref, isWantToGo),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          // 押し済みの場合は塗りつぶしスタイルに変更
                          color: isWantToGo ? Colors.pink.shade50 : null,
                          border: Border.all(
                            color: isWantToGo
                                ? Colors.pink.shade400
                                : Colors.pink.shade200,
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              // 押し済みなら塗りつぶしハートアイコン
                              isWantToGo
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              size: 14,
                              color: Colors.pink.shade400,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              // 押し済みでもテキストは「行きたい」のまま（機能は取り消し）
                              '行きたい',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.pink.shade400,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${post.wantToGoCount}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 「行きたい」ボタンのタップ処理（1回のみ+取り消し対応）
  void _toggleWantToGo(WidgetRef ref, bool isAlreadyWantToGo) {
    final userId = ref.read(currentUserIdProvider);
    // サービス側のtoggleWantToGoを呼び出し（+1/-1切替対応済み）
    ref.read(postServiceProvider).toggleWantToGo(
          postId: post.postId,
          userId: userId,
        );
    // Provider側の押下済みIDセットを更新
    final currentIds = ref.read(wantToGoPostIdsProvider);
    if (isAlreadyWantToGo) {
      // 取り消し: セットから削除
      ref.read(wantToGoPostIdsProvider.notifier).state =
          currentIds.where((id) => id != post.postId).toSet();
    } else {
      // 追加: セットに追加
      ref.read(wantToGoPostIdsProvider.notifier).state = {
        ...currentIds,
        post.postId,
      };
    }
    // フィードをリフレッシュする
    ref.invalidate(postsProvider);
  }

  /// イベント詳細画面へ遷移（eventIdからイベントを検索）
  void _navigateToEventDetail(BuildContext context, WidgetRef ref) {
    final eventsAsync = ref.read(eventsProvider);
    eventsAsync.whenData((events) {
      final matchingEvent = events.where((e) => e.id == post.eventId).toList();
      if (matchingEvent.isNotEmpty) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _EventDetailPlaceholder(eventId: post.eventId),
          ),
        );
      }
    });
  }

  /// スポット名からカテゴリ色を推定する
  Color _spotColor(String spotName) {
    if (spotName.contains('動物園') || spotName.contains('自然')) {
      return const Color(0xFF4CAF50);
    } else if (spotName.contains('祭') || spotName.contains('花火')) {
      return const Color(0xFFFF9800);
    } else if (spotName.contains('海') || spotName.contains('しまなみ')) {
      return const Color(0xFF2196F3);
    } else if (spotName.contains('温泉')) {
      return const Color(0xFF9C27B0);
    }
    return const Color(0xFF607D8B);
  }

  /// スポット名からアイコンを推定する
  IconData _spotIcon(String spotName) {
    if (spotName.contains('動物園') || spotName.contains('自然')) {
      return Icons.park;
    } else if (spotName.contains('祭') || spotName.contains('花火')) {
      return Icons.celebration;
    } else if (spotName.contains('海') || spotName.contains('しまなみ')) {
      return Icons.sailing;
    } else if (spotName.contains('温泉')) {
      return Icons.hot_tub;
    }
    return Icons.place;
  }

  /// 投稿日時を「〇時間前」形式に変換する
  String _formatTimeAgo(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime);
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}分前';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}時間前';
    } else {
      return '${diff.inDays}日前';
    }
  }
}

/// イベント詳細画面のプレースホルダー（ナビゲーション用）
/// 実際にはeventIdからEventDetailScreenへ遷移する
class _EventDetailPlaceholder extends StatelessWidget {
  final String eventId;
  const _EventDetailPlaceholder({required this.eventId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('イベント詳細')),
      body: Center(child: Text('イベントID: $eventId')),
    );
  }
}
