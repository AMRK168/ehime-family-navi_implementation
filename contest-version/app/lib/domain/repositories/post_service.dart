import '../models/spot_post.dart';

/// 投稿サービスの抽象インターフェース
abstract class PostService {
  /// 投稿一覧取得（新着順）
  Future<List<SpotPost>> fetchPosts({
    String? regionId,
    String? spotId,
    int limit = 20,
    String? lastPostId, // ページネーション用
  });

  /// イベントIDで投稿を取得
  Future<List<SpotPost>> getPostsByEventId(String eventId, {int limit = 20});

  /// 投稿作成
  Future<SpotPost> createPost({
    required String userId,
    required String nickname,
    required String spotId,
    required String eventId,
    required String spotName,
    required String text,
    String? imageUrl,
    String? videoUrl,
    String? thumbnailUrl,
    String mediaType = 'text',
    String? postingRightId,
  });

  /// 「行きたい」を押す
  Future<void> toggleWantToGo({
    required String postId,
    required String userId,
  });

  /// 通報
  Future<void> reportPost({
    required String postId,
    required String userId,
    required String reason,
  });
}
