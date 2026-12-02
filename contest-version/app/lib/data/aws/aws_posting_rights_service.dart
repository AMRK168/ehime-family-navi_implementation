import '../../domain/models/posting_right.dart';
import 'api_client.dart';

/// Daily Token情報
class DailyToken {
  final int maxPosts;
  final int usedCount;
  final int remaining;

  const DailyToken({
    required this.maxPosts,
    required this.usedCount,
    required this.remaining,
  });

  factory DailyToken.fromJson(Map<String, dynamic> json) {
    return DailyToken(
      maxPosts: json['max_posts'] as int? ?? 0,
      usedCount: json['used_count'] as int? ?? 0,
      remaining: json['remaining'] as int? ?? 0,
    );
  }
}

/// 発信権レスポンス（ユーザー種別対応）
class PostingRightsResponse {
  final List<PostingRight> rights;
  final int totalCount;
  final String accountType;
  final bool unlimited;
  final DailyToken? dailyToken;

  const PostingRightsResponse({
    required this.rights,
    required this.totalCount,
    required this.accountType,
    required this.unlimited,
    this.dailyToken,
  });
}

/// 発信権サービス（AWS API実装）
///
/// GET /posting-rights エンドポイントから有効な発信権一覧を取得する。
/// 認証済みユーザーの未消費かつ期限内の発信権のみ返却される。
class AwsPostingRightsService {
  final ApiClient _client;

  AwsPostingRightsService(this._client);

  /// 有効な発信権一覧を取得する（レガシー互換: List<PostingRight>を返す）
  ///
  /// サーバーは認証トークンからユーザーを特定し、
  /// 未消費かつ有効期限内のCheckin_Posting_Rightを返却する。
  /// API未実装・ネットワークエラー時は空リストを返す（FABグレーアウト）。
  Future<List<PostingRight>> getPostingRights() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/posting-rights',
        fromJson: (json) => json,
      );
      final items = (response['posting_rights'] ?? []) as List;
      return items
          .map((item) =>
              PostingRight.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      // API未実装時やネットワークエラー時は空リスト
      // → FABグレーアウト表示になる
      return [];
    }
  }

  /// 発信権情報を拡張レスポンスとして取得する
  ///
  /// Daily Token情報、アカウント種別、unlimited フラグを含む。
  /// 事業者/メディアの場合は dailyToken が non-null で返る。
  Future<PostingRightsResponse> getPostingRightsExtended() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/posting-rights',
        fromJson: (json) => json,
      );

      final items = (response['posting_rights'] ?? []) as List;
      final rights = items
          .map((item) =>
              PostingRight.fromJson(item as Map<String, dynamic>))
          .toList();

      final accountType = response['account_type'] as String? ?? 'consumer';
      final unlimited = response['unlimited'] as bool? ?? false;
      final totalCount = response['count'] as int? ?? rights.length;

      DailyToken? dailyToken;
      if (response['daily_token'] != null) {
        dailyToken = DailyToken.fromJson(
            response['daily_token'] as Map<String, dynamic>);
      }

      return PostingRightsResponse(
        rights: rights,
        totalCount: totalCount,
        accountType: accountType,
        unlimited: unlimited,
        dailyToken: dailyToken,
      );
    } catch (e) {
      return const PostingRightsResponse(
        rights: [],
        totalCount: 0,
        accountType: 'consumer',
        unlimited: false,
      );
    }
  }
}
