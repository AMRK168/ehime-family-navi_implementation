import '../../domain/models/spot_post.dart';
import '../../domain/repositories/post_service.dart';
import 'api_client.dart';
import 'serializers/spot_post_serializer.dart';

/// PostServiceのAWS API実装
///
/// Requirements 2.1: API Gatewayが公開するRESTエンドポイントへ接続する。
/// Requirements 14.1: PostServiceインターフェースを変更せずに実装する。
/// Requirements 16.1, 16.2, 16.3: 「行きたい」トグル（サーバー側で
///   user_want_to_goテーブル管理 + wantToGoCountのアトミック更新）。
/// Requirements 16.5: 投稿閲覧時にユーザーの行きたい状態をサーバーから取得。
class AwsPostService implements PostService {
  final ApiClient _client;

  /// [client] 共通ApiClientインスタンス（認証・リトライ・ログのインターセプター付き）
  AwsPostService(this._client);

  /// 投稿一覧取得（新着順）
  ///
  /// GET /posts?region={regionId}&spot_id={spotId}&limit={limit}&last_post_id={lastPostId}
  /// サーバーは新着順（created_at DESC）でソートして返却する。
  @override
  Future<List<SpotPost>> fetchPosts({
    String? regionId,
    String? spotId,
    int limit = 20,
    String? lastPostId,
  }) async {
    final queryParameters = <String, dynamic>{
      'limit': limit,
    };
    if (regionId != null) {
      queryParameters['region'] = regionId;
    }
    if (spotId != null) {
      queryParameters['spot_id'] = spotId;
    }
    if (lastPostId != null) {
      queryParameters['last_post_id'] = lastPostId;
    }

    final response = await _client.get<Map<String, dynamic>>(
      '/posts',
      queryParameters: queryParameters,
      fromJson: (json) => json,
    );

    final items = response['items'] as List<dynamic>? ?? [];
    return items
        .map((item) =>
            SpotPostSerializer.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  /// イベントIDで投稿を取得
  ///
  /// GET /posts?event_id={eventId}&limit={limit}
  @override
  Future<List<SpotPost>> getPostsByEventId(String eventId, {int limit = 20}) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/posts',
      queryParameters: <String, dynamic>{
        'event_id': eventId,
        'limit': limit,
      },
      fromJson: (json) => json,
    );

    final items = response['items'] as List<dynamic>? ?? [];
    return items
        .map((item) =>
            SpotPostSerializer.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  /// 投稿作成
  ///
  /// POST /posts
  /// リクエストボディにSpotPost作成情報をJSON形式で送信する。
  /// サーバー側でpost_id, created_at, wantToGoCount=0を付与して返却する。
  /// video_url, thumbnail_url, media_type に対応。
  @override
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
  }) async {
    final data = <String, dynamic>{
      'user_id': userId,
      'nickname': nickname,
      'spot_id': spotId,
      'event_id': eventId,
      'spot_name': spotName,
      'text': text,
      'media_type': mediaType,
    };
    if (imageUrl != null) {
      data['image_url'] = imageUrl;
    }
    if (videoUrl != null) {
      data['video_url'] = videoUrl;
    }
    if (thumbnailUrl != null) {
      data['thumbnail_url'] = thumbnailUrl;
    }
    if (postingRightId != null) {
      data['posting_right_id'] = postingRightId;
    }

    return await _client.post<SpotPost>(
      '/posts',
      data: data,
      fromJson: (json) => SpotPostSerializer.fromJson(json),
    );
  }

  /// 「行きたい」トグル
  ///
  /// POST /posts/{postId}/want-to-go
  /// サーバー側でトグルロジックを処理する:
  /// - user_want_to_goレコードが存在しなければINSERT + wantToGoCount++
  /// - 既に存在すればDELETE + wantToGoCount--
  /// Requirements 16.1, 16.2, 16.3: アトミックなカウント更新はサーバー側で保証。
  @override
  Future<void> toggleWantToGo({
    required String postId,
    required String userId,
  }) async {
    await _client.post<Map<String, dynamic>>(
      '/posts/$postId/want-to-go',
      data: {'user_id': userId},
      fromJson: (json) => json,
    );
  }

  /// 投稿通報
  ///
  /// POST /posts/{postId}/report
  /// サーバーが通報レコードを作成し、モデレーションキューに追加する。
  @override
  Future<void> reportPost({
    required String postId,
    required String userId,
    required String reason,
  }) async {
    await _client.post<Map<String, dynamic>>(
      '/posts/$postId/report',
      data: {
        'user_id': userId,
        'reason': reason,
      },
      fromJson: (json) => json,
    );
  }
}
