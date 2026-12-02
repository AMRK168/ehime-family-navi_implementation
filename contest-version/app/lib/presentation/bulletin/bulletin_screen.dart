import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/feature_flags.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../../domain/models/spot_post.dart';
import '../sns/sns_profile_settings_screen.dart';
import 'event_detail_screen.dart';

/// LocaLens画面（旧: みんなの体験画面）
/// 縦スクロールフィード形式。各投稿に薄い外枠を設ける。
/// 「LocaLens」タイトルはリスト最上部に配置しスクロールで消える。
/// BottomNavBarのLocaLensタップで最上部へスクロール＋投稿更新。
class BulletinScreen extends ConsumerStatefulWidget {
  final ScrollController? scrollController;

  const BulletinScreen({super.key, this.scrollController});

  @override
  ConsumerState<BulletinScreen> createState() => _BulletinScreenState();
}

class _BulletinScreenState extends ConsumerState<BulletinScreen> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = widget.scrollController ?? ScrollController();
  }

  @override
  void dispose() {
    // 外部から渡された場合はdisposeしない
    if (widget.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final postsAsync = ref.watch(postsProvider);

    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? Colors.white : Colors.black;
    final textColor = isLight ? Colors.black : Colors.white;
    final subTextColor = isLight ? Colors.grey.shade600 : Colors.grey.shade400;
    final borderColor = isLight ? Colors.grey.shade300 : Colors.grey.shade700;

    return Scaffold(
      backgroundColor: Colors.transparent,
      // AppBarなし — タイトルはリスト内に配置
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE8FF), Color(0xFFFFF0F5), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.3, 1.0],
          ),
        ),
        child: SafeArea(
          child: postsAsync.when(
            loading: () =>
                Center(child: CircularProgressIndicator(color: textColor)),
            error: (e, _) => Center(
              child: Text('エラー: $e', style: TextStyle(color: textColor)),
            ),
            data: (posts) {
              if (posts.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.article_outlined,
                        size: 64,
                        color: subTextColor,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'まだ投稿がありません',
                        style: TextStyle(color: subTextColor, fontSize: 16),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                itemCount: posts.length + 1, // +1 for header
                itemBuilder: (context, index) {
                  // 最初のアイテム = LocaLens ヘッダー（スクロールで消える）
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'LocaLens',
                            style: TextStyle(
                              color: Color(0xFF1A1A2E),
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          if (FeatureFlags.enableSnsProfileSettings)
                            IconButton(
                              icon: Icon(Icons.settings, color: textColor),
                              tooltip: 'SNSプロフィール設定',
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const SnsProfileSettingsScreen(),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    );
                  }

                  final post = posts[index - 1];
                  return _PostCard(
                    post: post,
                    isLight: isLight,
                    bgColor: bgColor,
                    textColor: textColor,
                    subTextColor: subTextColor,
                    borderColor: borderColor,
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 個別投稿カード（薄い外枠付き）
class _PostCard extends ConsumerWidget {
  final SpotPost post;
  final bool isLight;
  final Color bgColor;
  final Color textColor;
  final Color subTextColor;
  final Color borderColor;

  const _PostCard({
    required this.post,
    required this.isLight,
    required this.bgColor,
    required this.textColor,
    required this.subTextColor,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasImage = post.imageUrl != null && post.imageUrl!.isNotEmpty;

    // 閲覧数カウント: 1ユーザーにつき1回のみ
    _recordView(ref);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: borderColor, width: 0.8),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 写真/動画（画像がある場合のみ表示）
          if (hasImage)
            Container(
              width: double.infinity,
              height: 280,
              decoration: BoxDecoration(
                color: isLight ? Colors.grey.shade200 : Colors.grey.shade800,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.photo_camera_outlined,
                      size: 48,
                      color: subTextColor,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '📷 写真あり',
                      style: TextStyle(color: subTextColor, fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),

          // メッセージ（テンプレート文）— 写真の真下（or カードの先頭）
          Padding(
            padding: EdgeInsets.fromLTRB(14, hasImage ? 12 : 16, 14, 4),
            child: Text(
              '${post.spotName}で体験しました！',
              style: TextStyle(
                color: textColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

          // ユーザーコメント
          if (post.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
              child: Text(
                post.text,
                style: TextStyle(color: subTextColor, fontSize: 13),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),

          // アイコン + ニックネーム + いいね/閲覧数
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(
              children: [
                // アイコン（タップでプロフィール画面へ遷移）
                GestureDetector(
                  onTap: () => _navigateToProfile(context),
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: isLight
                        ? Colors.grey.shade300
                        : Colors.grey.shade700,
                    child: Icon(Icons.person, size: 16, color: subTextColor),
                  ),
                ),
                const SizedBox(width: 8),
                // ニックネーム（タップでプロフィール画面へ遷移）
                GestureDetector(
                  onTap: () => _navigateToProfile(context),
                  child: Text(
                    post.nickname,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    ref
                        .read(postServiceProvider)
                        .toggleWantToGo(
                          postId: post.postId,
                          userId: 'current_user',
                        );
                    ref.invalidate(postsProvider);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.favorite, size: 14, color: subTextColor),
                      const SizedBox(width: 3),
                      Text(
                        '${post.wantToGoCount}',
                        style: TextStyle(color: subTextColor, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // イベントタグ — 一番下（強調版: 参加数 + 閲覧数付き、タップでイベント詳細ページ遷移）
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: GestureDetector(
              onTap: () => _navigateToEventDetail(context),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isLight
                      ? Colors.blue.shade50
                      : Colors.blue.shade900.withAlpha(80),
                  border: Border.all(
                    color: isLight
                        ? Colors.blue.shade200
                        : Colors.blue.shade700,
                    width: 1,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.event,
                      size: 16,
                      color: isLight
                          ? Colors.blue.shade700
                          : Colors.blue.shade300,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        post.spotName,
                        style: TextStyle(
                          color: isLight
                              ? Colors.blue.shade800
                              : Colors.blue.shade200,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // 行きたい数
                    Icon(
                      Icons.favorite,
                      size: 13,
                      color: isLight
                          ? Colors.blue.shade600
                          : Colors.blue.shade400,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${post.wantToGoCount}',
                      style: TextStyle(
                        color: isLight
                            ? Colors.blue.shade600
                            : Colors.blue.shade400,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(width: 10),
                    // 閲覧数（Providerで管理、1ユーザーにつき1回のみ加算）
                    Icon(
                      Icons.visibility,
                      size: 13,
                      color: isLight
                          ? Colors.blue.shade600
                          : Colors.blue.shade400,
                    ),
                    const SizedBox(width: 3),
                    Consumer(
                      builder: (context, ref, _) {
                        final viewCounts = ref.watch(postViewCountsProvider);
                        final count = viewCounts[post.postId] ?? 0;
                        return Text(
                          '$count',
                          style: TextStyle(
                            color: isLight
                                ? Colors.blue.shade600
                                : Colors.blue.shade400,
                            fontSize: 11,
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: isLight
                          ? Colors.blue.shade400
                          : Colors.blue.shade500,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _navigateToProfile(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _UserPostsScreen(
          userId: post.userId,
          nickname: post.nickname,
          isLight: isLight,
        ),
      ),
    );
  }

  void _navigateToEventDetail(BuildContext context) {
    // LocaLensからイベント詳細へ遷移。戻るボタンでLocaLensに戻る（Navigator.pop）。
    // ホーム検索から遷移する場合も同じEventDetailScreenを使うが、
    // 別途pushしているのでpopで元の画面に戻る仕組みは自動的に分離される。
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => _LocaLensEventDetailWrapper(
          eventId: post.eventId,
          spotName: post.spotName,
          isLight: isLight,
        ),
      ),
    );
  }

  /// 閲覧数を記録する（1ユーザーにつき1投稿1回のみ）
  /// build()中のstate変更を防ぐためFutureでラップ
  void _recordView(WidgetRef ref) {
    final userId = ref.read(currentUserIdProvider);
    final viewedSet = ref.read(viewedPostIdsProvider);
    final key = '${userId}_${post.postId}';

    // このユーザーがまだこの投稿を閲覧していなければカウント+1
    if (!viewedSet.contains(key)) {
      Future(() {
        ref.read(viewedPostIdsProvider.notifier).state = {...viewedSet, key};
        final counts = ref.read(postViewCountsProvider);
        final currentCount = counts[post.postId] ?? 0;
        ref.read(postViewCountsProvider.notifier).state = {
          ...counts,
          post.postId: currentCount + 1,
        };
      });
    }
  }
}

/// ユーザーの過去投稿一覧画面（アイコンタップ時に表示）
class _UserPostsScreen extends ConsumerWidget {
  final String userId;
  final String nickname;
  final bool isLight;

  const _UserPostsScreen({
    required this.userId,
    required this.nickname,
    required this.isLight,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final postsAsync = ref.watch(postsProvider);
    final bgColor = isLight ? Colors.white : Colors.black;
    final textColor = isLight ? Colors.black : Colors.white;
    final subTextColor = isLight ? Colors.grey.shade600 : Colors.grey.shade400;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        foregroundColor: textColor,
        title: Text(
          '$nicknameの投稿',
          style: TextStyle(color: textColor, fontSize: 18),
        ),
        elevation: 0,
      ),
      body: postsAsync.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: textColor)),
        error: (e, _) => Center(
          child: Text('エラー: $e', style: TextStyle(color: textColor)),
        ),
        data: (allPosts) {
          final userPosts = allPosts.where((p) => p.userId == userId).toList();

          if (userPosts.isEmpty) {
            return Center(
              child: Text('投稿はまだありません', style: TextStyle(color: subTextColor)),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: userPosts.length,
            itemBuilder: (context, index) {
              final post = userPosts[index];
              final hasImage =
                  post.imageUrl != null && post.imageUrl!.isNotEmpty;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isLight
                        ? Colors.grey.shade300
                        : Colors.grey.shade700,
                    width: 0.8,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 画像プレースホルダー（ある場合のみ）
                    if (hasImage)
                      Container(
                        width: double.infinity,
                        height: 160,
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: isLight
                              ? Colors.grey.shade200
                              : Colors.grey.shade800,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: Icon(Icons.photo, color: subTextColor),
                        ),
                      ),
                    Text(
                      post.spotName,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      post.text,
                      style: TextStyle(color: subTextColor, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${post.createdAt.month}/${post.createdAt.day}',
                      style: TextStyle(color: subTextColor, fontSize: 11),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// LocaLensからイベント詳細へ遷移するラッパー
/// イベントIDからイベントオブジェクトを取得し、既存のEventDetailScreenを表示する。
/// 戻るボタンを押すとLocaLensに戻る（Navigator.pop）。
/// ホーム検索から遷移する場合は別のpushスタックになるので、
/// ユーザーから見えるものは同じだが戻り先が異なる。
class _LocaLensEventDetailWrapper extends ConsumerWidget {
  final String eventId;
  final String spotName;
  final bool isLight;

  const _LocaLensEventDetailWrapper({
    required this.eventId,
    required this.spotName,
    required this.isLight,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventProvider = ref.watch(eventProviderInstance);

    return FutureBuilder<EventDetail>(
      future: eventProvider.getEventDetail(eventId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            backgroundColor: isLight ? Colors.white : Colors.black,
            appBar: AppBar(
              backgroundColor: isLight ? Colors.white : Colors.black,
              foregroundColor: isLight ? Colors.black : Colors.white,
              title: Text(spotName),
            ),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasData) {
          final detail = snapshot.data!;
          final event = Event(
            id: detail.id,
            title: detail.title,
            category: detail.category,
            sponsorId: detail.sponsorId,
            requiresReservation: detail.requiresReservation,
            dateTime: detail.dateTime,
            location: detail.location,
          );
          return EventDetailScreen(event: event);
        }

        // イベントが見つからない場合のフォールバック
        return Scaffold(
          backgroundColor: isLight ? Colors.white : Colors.black,
          appBar: AppBar(
            backgroundColor: isLight ? Colors.white : Colors.black,
            foregroundColor: isLight ? Colors.black : Colors.white,
            title: Text(spotName),
          ),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.event,
                  size: 64,
                  color: isLight ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
                const SizedBox(height: 16),
                Text(
                  spotName,
                  style: TextStyle(
                    color: isLight ? Colors.black : Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'イベント情報を取得できませんでした',
                  style: TextStyle(
                    color: isLight
                        ? Colors.grey.shade600
                        : Colors.grey.shade400,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 投稿ごとの閲覧数を管理するProvider
/// key: postId, value: 閲覧数
final postViewCountsProvider = StateProvider<Map<String, int>>((ref) => {});

/// ユーザーが既に閲覧した投稿を記録するProvider
/// "userId_postId" の形式でSetに保持。1ユーザーにつき1投稿1回のみカウント。
final viewedPostIdsProvider = StateProvider<Set<String>>((ref) => {});
