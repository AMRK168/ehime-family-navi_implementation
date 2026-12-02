import 'api_client.dart';

/// LocaLensプロフィールの集計統計データ
///
/// Requirements 18.1: 投稿数、行きたい受信合計、フォロワー数、フォロー数
/// Requirements 18.2: 他ユーザー閲覧時にフォロー状態を付加
class LocaLensProfileStats {
  /// 対象ユーザーID
  final String userId;

  /// 表示名
  final String displayName;

  /// アバター画像URL（未設定の場合null）
  final String? avatarUrl;

  /// LocaLens投稿数
  final int postCount;

  /// 全投稿の「行きたい」受信合計
  final int totalWantToGoReceived;

  /// フォロワー数
  final int followerCount;

  /// フォロー中の人数
  final int followingCount;

  /// リクエスト元ユーザーが対象ユーザーをフォローしているか
  /// 自分自身のプロフィール閲覧時はfalse
  final bool isFollowedByMe;

  const LocaLensProfileStats({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.postCount,
    required this.totalWantToGoReceived,
    required this.followerCount,
    required this.followingCount,
    required this.isFollowedByMe,
  });

  /// APIレスポンスJSONからLocaLensProfileStatsを生成する
  factory LocaLensProfileStats.fromJson(Map<String, dynamic> json) {
    return LocaLensProfileStats(
      userId: json['user_id'] as String,
      displayName: json['display_name'] as String,
      avatarUrl: json['avatar_url'] as String?,
      postCount: json['post_count'] as int? ?? 0,
      totalWantToGoReceived:
          json['total_want_to_go_received'] as int? ?? 0,
      followerCount: json['follower_count'] as int? ?? 0,
      followingCount: json['following_count'] as int? ?? 0,
      isFollowedByMe: json['is_followed_by_me'] as bool? ?? false,
    );
  }

  /// LocaLensProfileStatsをJSON形式に変換する
  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'display_name': displayName,
      'avatar_url': avatarUrl,
      'post_count': postCount,
      'total_want_to_go_received': totalWantToGoReceived,
      'follower_count': followerCount,
      'following_count': followingCount,
      'is_followed_by_me': isFollowedByMe,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocaLensProfileStats &&
          runtimeType == other.runtimeType &&
          userId == other.userId &&
          displayName == other.displayName &&
          avatarUrl == other.avatarUrl &&
          postCount == other.postCount &&
          totalWantToGoReceived == other.totalWantToGoReceived &&
          followerCount == other.followerCount &&
          followingCount == other.followingCount &&
          isFollowedByMe == other.isFollowedByMe;

  @override
  int get hashCode => Object.hash(
        userId,
        displayName,
        avatarUrl,
        postCount,
        totalWantToGoReceived,
        followerCount,
        followingCount,
        isFollowedByMe,
      );

  @override
  String toString() =>
      'LocaLensProfileStats(userId: $userId, displayName: $displayName, '
      'postCount: $postCount, totalWantToGoReceived: $totalWantToGoReceived, '
      'followerCount: $followerCount, followingCount: $followingCount, '
      'isFollowedByMe: $isFollowedByMe)';
}

/// LocaLensプロフィール集計データのAWS API実装
///
/// Requirements 18.1: LocaLensプロフィール集計データ（投稿数、行きたい受信合計、
///   フォロワー数、フォロー数）を返却する。
/// Requirements 18.2: 他ユーザー閲覧時にフォロー状態（リクエスト元ユーザーが
///   対象ユーザーをフォローしているか）を付加する。
/// Requirements 18.3: 行きたい受信合計はユーザーの全投稿のwantToGoCountの合計。
/// Requirements 18.4: キャッシュ更新は5秒以内。
/// Requirements 18.5: user_localens_statsテーブルを参照する。
class AwsLocaLensProfileService {
  final ApiClient _client;

  /// [client] 共通ApiClientインスタンス（認証・リトライ・ログのインターセプター付き）
  AwsLocaLensProfileService(this._client);

  /// LocaLensプロフィール集計データを取得する
  ///
  /// GET /users/{userId}/localens-profile?current_user_id={currentUserId}
  ///
  /// サーバー側で以下を実行:
  /// 1. user_localens_statsテーブルから対象ユーザーの集計データを取得
  /// 2. usersテーブルからdisplay_name, avatar_urlを取得
  /// 3. user_followsテーブルでフォロー状態を確認
  /// 4. 結合結果を返却
  ///
  /// [userId] 集計データを取得する対象ユーザーのID
  /// [currentUserId] リクエスト元ユーザーのID（フォロー状態判定に使用）
  ///
  /// Requirements 18.1, 18.2, 18.3, 18.4, 18.5
  Future<LocaLensProfileStats> getProfile({
    required String userId,
    required String currentUserId,
  }) async {
    return await _client.get<LocaLensProfileStats>(
      '/users/$userId/localens-profile',
      queryParameters: {
        'current_user_id': currentUserId,
      },
      fromJson: (json) => LocaLensProfileStats.fromJson(json),
    );
  }
}
