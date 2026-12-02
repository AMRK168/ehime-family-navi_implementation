import 'api_client.dart';
import 'aws_want_to_go_service.dart';

/// フォロー操作の結果
///
/// Requirements 17.1: フォロー時のレスポンスを表す。
/// [isNowFollowing] がtrueならフォロー追加、falseならフォロー解除を示す。
class FollowResult {
  /// true: フォローした, false: フォロー解除した
  final bool isNowFollowing;

  /// 操作後のフォロワー数
  final int newFollowerCount;

  const FollowResult({
    required this.isNowFollowing,
    required this.newFollowerCount,
  });

  factory FollowResult.fromJson(Map<String, dynamic> json) {
    return FollowResult(
      isNowFollowing: json['is_now_following'] as bool,
      newFollowerCount: json['new_follower_count'] as int,
    );
  }
}

/// フォロワー/フォロー中ユーザーの概要情報
class FollowUserSummary {
  final String userId;
  final String displayName;
  final String? avatarUrl;
  final String followedAt;

  const FollowUserSummary({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.followedAt,
  });

  factory FollowUserSummary.fromJson(Map<String, dynamic> json) {
    return FollowUserSummary(
      userId: json['user_id'] as String,
      displayName: json['display_name'] as String,
      avatarUrl: json['avatar_url'] as String?,
      followedAt: json['followed_at'] as String,
    );
  }
}

/// フォロー/フォロワー機能のAWS API実装
///
/// Requirements 17.1: フォロー（user_follows INSERT）
/// Requirements 17.2: フォロー解除（user_follows DELETE）
/// Requirements 17.3: フォロワー数・フォロー数の取得
/// Requirements 17.4: フォロー状態の確認
/// Requirements 17.5: フォロー中一覧（最大50件、ページネーション）
/// Requirements 17.6: フォロワー一覧（最大50件、ページネーション）
/// Requirements 17.7: UNIQUE制約による重複防止
/// Requirements 17.8: 自己フォロー防止
class AwsFollowService {
  final ApiClient _client;

  /// [client] 共通ApiClientインスタンス（認証・リトライ・ログのインターセプター付き）
  AwsFollowService(this._client);

  /// フォローする（POST /users/{targetUserId}/follow）
  ///
  /// サーバー側でuser_followsテーブルへINSERTし、
  /// user_localens_statsのfollower_count/following_countをトリガーで更新する。
  /// 自己フォロー時はAPIが400エラーを返す（Req 17.8）。
  /// UNIQUE(follower_id, followee_id)制約により重複が防止される（Req 17.7）。
  ///
  /// Requirements: 17.1, 17.7, 17.8
  Future<FollowResult> follow({
    required String targetUserId,
    required String currentUserId,
  }) async {
    final response = await _client.post<Map<String, dynamic>>(
      '/users/$targetUserId/follow',
      data: {'current_user_id': currentUserId},
      fromJson: (json) => json,
    );
    return FollowResult.fromJson(response);
  }

  /// フォロー解除（DELETE /users/{targetUserId}/follow）
  ///
  /// サーバー側でuser_followsテーブルから対応レコードをDELETEし、
  /// user_localens_statsのfollower_count/following_countをトリガーで更新する。
  ///
  /// Requirements: 17.2
  Future<FollowResult> unfollow({
    required String targetUserId,
    required String currentUserId,
  }) async {
    final response = await _client.delete<Map<String, dynamic>>(
      '/users/$targetUserId/follow',
      data: {'current_user_id': currentUserId},
      fromJson: (json) => json,
    );
    return FollowResult.fromJson(response);
  }

  /// フォロワー一覧取得（GET /users/{userId}/followers）
  ///
  /// ページネーション対応（page, limit指定可能、最大50件/リクエスト）。
  /// 結果はcreated_at降順（新しい順）でソートされる。
  ///
  /// Requirements: 17.6
  Future<PaginatedResult<FollowUserSummary>> getFollowers({
    required String userId,
    int page = 1,
    int limit = 50,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/users/$userId/followers',
      queryParameters: {
        'page': page,
        'limit': limit,
      },
      fromJson: (json) => json,
    );

    final items = (response['items'] as List<dynamic>)
        .map((item) =>
            FollowUserSummary.fromJson(item as Map<String, dynamic>))
        .toList();

    return PaginatedResult<FollowUserSummary>(
      items: items,
      totalCount: response['total_count'] as int,
      page: response['page'] as int,
      limit: response['limit'] as int,
      hasMore: response['has_more'] as bool,
    );
  }

  /// フォロー中一覧取得（GET /users/{userId}/following）
  ///
  /// ページネーション対応（page, limit指定可能、最大50件/リクエスト）。
  /// 結果はcreated_at降順（新しい順）でソートされる。
  ///
  /// Requirements: 17.5
  Future<PaginatedResult<FollowUserSummary>> getFollowing({
    required String userId,
    int page = 1,
    int limit = 50,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/users/$userId/following',
      queryParameters: {
        'page': page,
        'limit': limit,
      },
      fromJson: (json) => json,
    );

    final items = (response['items'] as List<dynamic>)
        .map((item) =>
            FollowUserSummary.fromJson(item as Map<String, dynamic>))
        .toList();

    return PaginatedResult<FollowUserSummary>(
      items: items,
      totalCount: response['total_count'] as int,
      page: response['page'] as int,
      limit: response['limit'] as int,
      hasMore: response['has_more'] as bool,
    );
  }

  /// フォロー状態確認
  ///
  /// currentUserIdがtargetUserIdをフォローしているかを確認する。
  /// フォロワー一覧APIを使って確認するか、専用エンドポイントを使用する。
  /// ここではフォロー中一覧の1ページ目を取得して確認する簡易実装。
  /// （実際のプロダクションではプロフィールAPIがフォロー状態を含めて返却する）
  ///
  /// Requirements: 17.4
  Future<bool> isFollowing({
    required String currentUserId,
    required String targetUserId,
  }) async {
    // プロフィールAPIがフォロー状態を返すため、通常はそちらを使用する。
    // このメソッドはフォロー状態のみ確認する軽量な代替手段として提供。
    try {
      // currentUserのフォロー中一覧からtargetUserを検索
      // プロフィールAPIがis_followingフラグを返す設計のため、
      // このメソッドはフォールバック用
      final followingResponse = await _client.get<Map<String, dynamic>>(
        '/users/$currentUserId/following',
        queryParameters: {
          'page': 1,
          'limit': 50,
        },
        fromJson: (json) => json,
      );

      final followingItems = followingResponse['items'] as List<dynamic>;
      return followingItems.any(
        (item) => (item as Map<String, dynamic>)['user_id'] == targetUserId,
      );
    } catch (_) {
      return false;
    }
  }
}
