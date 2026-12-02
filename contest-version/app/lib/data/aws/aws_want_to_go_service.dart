import 'api_client.dart';

/// 「行きたい」トグル結果
///
/// Requirements 16.1, 16.2: トグル操作の結果を表す。
/// [isNowWantToGo] がtrueなら追加、falseなら取消を示す。
class WantToGoResult {
  /// true: 行きたいが追加された, false: 行きたいが取消された
  final bool isNowWantToGo;

  /// トグル後のwantToGoCount
  final int newCount;

  const WantToGoResult({
    required this.isNowWantToGo,
    required this.newCount,
  });

  factory WantToGoResult.fromJson(Map<String, dynamic> json) {
    return WantToGoResult(
      isNowWantToGo: json['is_now_want_to_go'] as bool,
      newCount: json['new_count'] as int,
    );
  }
}

/// ページネーション付きユーザーサマリ
///
/// GET /posts/{id}/want-to-go/users のレスポンス構造。
class UserSummary {
  final String userId;
  final String displayName;
  final String? avatarUrl;

  const UserSummary({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
  });

  factory UserSummary.fromJson(Map<String, dynamic> json) {
    return UserSummary(
      userId: json['user_id'] as String,
      displayName: json['display_name'] as String,
      avatarUrl: json['avatar_url'] as String?,
    );
  }
}

/// ページネーション付き結果
class PaginatedResult<T> {
  final List<T> items;
  final int totalCount;
  final int page;
  final int limit;
  final bool hasMore;

  const PaginatedResult({
    required this.items,
    required this.totalCount,
    required this.page,
    required this.limit,
    required this.hasMore,
  });
}

/// 「行きたい」リアクションのAWS API実装
///
/// Requirements 16.1: 行きたいレコードの作成（user_want_to_go INSERT）
/// Requirements 16.2: 行きたいレコードの削除（toggle off）
/// Requirements 16.3: wantToGoCountのアトミック更新
/// Requirements 16.4: ユーザープロフィール取得時の行きたい数返却
/// Requirements 16.5: 投稿閲覧時の行きたい状態表示
/// Requirements 16.6: UNIQUE制約による重複防止
class AwsWantToGoService {
  final ApiClient _client;

  /// [client] 共通ApiClientインスタンス（認証・リトライ・ログのインターセプター付き）
  AwsWantToGoService(this._client);

  /// 行きたいをトグル（POST /posts/{postId}/want-to-go）
  ///
  /// サーバー側でuser_want_to_goテーブルのINSERT/DELETEと
  /// spot_posts.want_to_go_countのアトミック更新を行う。
  /// UNIQUE(user_id, post_id)制約により重複が防止される。
  ///
  /// Requirements 16.1, 16.2, 16.3, 16.6
  Future<WantToGoResult> toggleWantToGo({
    required String postId,
    required String userId,
  }) async {
    final response = await _client.post<Map<String, dynamic>>(
      '/posts/$postId/want-to-go',
      data: {'user_id': userId},
      fromJson: (json) => json,
    );
    return WantToGoResult.fromJson(response);
  }

  /// 行きたいしたユーザー一覧取得（GET /posts/{postId}/want-to-go/users）
  ///
  /// ページネーション対応（page, limit指定可能）。
  /// 結果はcreated_at降順（新しい順）でソートされる。
  ///
  /// Requirements 16.4
  Future<PaginatedResult<UserSummary>> getWantToGoUsers({
    required String postId,
    int page = 1,
    int limit = 50,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/posts/$postId/want-to-go/users',
      queryParameters: {
        'page': page,
        'limit': limit,
      },
      fromJson: (json) => json,
    );

    final items = (response['items'] as List<dynamic>)
        .map((item) => UserSummary.fromJson(item as Map<String, dynamic>))
        .toList();

    return PaginatedResult<UserSummary>(
      items: items,
      totalCount: response['total_count'] as int,
      page: response['page'] as int,
      limit: response['limit'] as int,
      hasMore: response['has_more'] as bool,
    );
  }

  /// ユーザーが行きたいした投稿ID一覧取得
  ///
  /// ユーザープロフィール取得時に行きたい押下済みpostId一覧を返却する。
  /// UI側で投稿の行きたいボタンの状態表示に使用する。
  ///
  /// Requirements 16.4, 16.5
  Future<Set<String>> getUserWantToGoPostIds({
    required String userId,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/users/$userId/want-to-go-posts',
      fromJson: (json) => json,
    );

    final postIds = (response['post_ids'] as List<dynamic>)
        .map((id) => id as String)
        .toSet();

    return postIds;
  }
}
