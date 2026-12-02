import 'api_client.dart';
import '../../domain/models/event.dart';
import 'serializers/event_serializer.dart';

/// おすすめAPIレスポンスの結果モデル
class RecommendationResult {
  final List<Event> events;

  /// true=AIパーソナライズおすすめ, false=新着フォールバック
  final bool isPersonalized;

  const RecommendationResult({
    required this.events,
    required this.isPersonalized,
  });
}

/// AIおすすめイベント取得サービス
///
/// GET /recommendations — パーソナライズされたおすすめイベントを取得する。
/// サーバー側でユーザーのUser_PreferencesとCheckin_Historyを基に
/// おすすめイベントを生成して返す。
class AwsRecommendationApiService {
  final ApiClient _client;

  AwsRecommendationApiService(this._client);

  /// AIおすすめイベントを取得する。
  ///
  /// API未実装（404）やエラー時は空のRecommendationResultを返す。
  /// 呼び出し元がフォールバック処理（新着5件表示）を行う。
  Future<RecommendationResult> getRecommendations() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/recommendations',
        fromJson: (json) => json,
      );
      final items = (response['events'] ?? response['items'] ?? []) as List;
      final isPersonalized = response['is_personalized'] as bool? ?? false;
      final events = items
          .map((item) =>
              EventSerializer.fromJson(item as Map<String, dynamic>))
          .toList();
      return RecommendationResult(events: events, isPersonalized: isPersonalized);
    } catch (e) {
      // API未実装時は空結果を返す（呼び出し元がフォールバック処理）
      return const RecommendationResult(events: [], isPersonalized: false);
    }
  }
}
