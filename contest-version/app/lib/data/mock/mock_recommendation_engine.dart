import '../../domain/models/event.dart';
import '../../domain/repositories/recommendation_engine.dart';

/// モックおすすめエンジン実装
///
/// イベントメタデータ（カテゴリ、日付、人気度）のみを使用して
/// おすすめイベントを選定する。ユーザー個人情報は一切使用しない。
///
/// スコアリングロジック:
/// 1. カテゴリ多様性 — 同一カテゴリの連続を避ける
/// 2. 日付近接性 — currentDateに近い開催日のイベントを優先
/// 3. 人気度 — sponsorId付きイベントを若干優先
class MockRecommendationEngine implements RecommendationEngine {
  /// おすすめ結果の最大件数
  static const int _maxRecommendations = 5;

  /// 日付近接性の最高スコア閾値（7日以内）
  static const int _nearDateThresholdDays = 7;

  @override
  Future<List<Recommendation>> getRecommendations({
    required List<Event> events,
    required DateTime currentDate,
  }) async {
    // イベントが空の場合は空リストを返す
    if (events.isEmpty) {
      return [];
    }

    // 各イベントのスコアを算出
    final scoredEvents = events.map((event) {
      final score = _calculateScore(event, events, currentDate);
      final reason = _generateReason(event, currentDate);
      return Recommendation(
        event: event,
        score: score,
        reason: reason,
      );
    }).toList();

    // スコア降順でソート
    scoredEvents.sort((a, b) => b.score.compareTo(a.score));

    // カテゴリ多様性を考慮して最終的な結果を選定
    final diversified = _applyDiversityFilter(scoredEvents);

    // 上位5件を返す
    return diversified.take(_maxRecommendations).toList();
  }

  /// 総合スコアを算出する
  ///
  /// スコアは0.0〜1.0の範囲で正規化される。
  /// - 日付近接性: 最大0.5
  /// - カテゴリ多様性: 最大0.4
  /// - 人気度（スポンサー付き）: +0.1
  double _calculateScore(
    Event event,
    List<Event> allEvents,
    DateTime currentDate,
  ) {
    double score = 0.0;

    // 日付近接性スコア（最大0.5）
    score += _calculateDateProximityScore(event, currentDate);

    // カテゴリ多様性スコア（最大0.4）
    score += _calculateCategoryDiversityScore(event, allEvents);

    // 人気度スコア（スポンサー付き+0.1）
    score += _calculatePopularityScore(event);

    // スコアを0.0〜1.0の範囲にクランプ
    return score.clamp(0.0, 1.0);
  }

  /// 日付近接性スコアを算出する
  ///
  /// currentDateに近い開催日のイベントほど高スコア。
  /// 7日以内が最高スコア（0.5）、それ以降は距離に応じて減衰。
  double _calculateDateProximityScore(Event event, DateTime currentDate) {
    final daysDifference = event.dateTime.difference(currentDate).inDays.abs();

    if (daysDifference <= _nearDateThresholdDays) {
      // 7日以内: 最高スコア（0.5）
      return 0.5;
    } else if (daysDifference <= 14) {
      // 8〜14日: 中間スコア（0.3）
      return 0.3;
    } else if (daysDifference <= 30) {
      // 15〜30日: 低スコア（0.15）
      return 0.15;
    } else {
      // 30日以上: 最低スコア（0.05）
      return 0.05;
    }
  }

  /// カテゴリ多様性スコアを算出する
  ///
  /// 全イベント中でそのカテゴリの出現頻度が低いほど高スコア。
  /// これにより、同一カテゴリの連続を避け、多様な提案を促進する。
  double _calculateCategoryDiversityScore(Event event, List<Event> allEvents) {
    if (allEvents.isEmpty) return 0.4;

    // 同じカテゴリのイベント数をカウント
    final sameCategoryCount = allEvents
        .where((e) => e.category == event.category)
        .length;

    // カテゴリの出現割合（低いほど多様性に貢献）
    final categoryRatio = sameCategoryCount / allEvents.length;

    // 出現割合が低いほど高スコア（最大0.4）
    return (1.0 - categoryRatio) * 0.4;
  }

  /// 人気度スコアを算出する
  ///
  /// sponsorId付きイベントを若干優先する。
  double _calculatePopularityScore(Event event) {
    return event.sponsorId != null ? 0.1 : 0.0;
  }

  /// カテゴリ多様性フィルタを適用する
  ///
  /// スコア順にイベントを選定しつつ、同一カテゴリが連続しないように調整する。
  /// 上位イベントの中で、直前と同じカテゴリのイベントは順位を下げる。
  List<Recommendation> _applyDiversityFilter(
    List<Recommendation> sortedRecommendations,
  ) {
    if (sortedRecommendations.length <= 1) {
      return sortedRecommendations;
    }

    final result = <Recommendation>[];
    final remaining = List<Recommendation>.from(sortedRecommendations);

    while (result.length < _maxRecommendations && remaining.isNotEmpty) {
      // 直前のカテゴリを取得
      final lastCategory = result.isEmpty
          ? null
          : result.last.event.category;

      // 直前と異なるカテゴリのイベントを優先的に探す
      final nextIndex = remaining.indexWhere(
        (r) => r.event.category != lastCategory,
      );

      if (nextIndex >= 0) {
        // 異なるカテゴリが見つかった場合はそれを追加
        result.add(remaining.removeAt(nextIndex));
      } else {
        // すべて同じカテゴリの場合はスコア順に追加
        result.add(remaining.removeAt(0));
      }
    }

    return result;
  }

  /// おすすめ理由テキストを生成する
  String _generateReason(Event event, DateTime currentDate) {
    final daysDifference = event.dateTime.difference(currentDate).inDays;
    final reasons = <String>[];

    // 日付近接性に関する理由
    if (daysDifference >= 0 && daysDifference <= _nearDateThresholdDays) {
      reasons.add('開催日が近いです');
    } else if (daysDifference < 0) {
      reasons.add('最近開催されたイベントです');
    }

    // スポンサー付きイベントの理由
    if (event.sponsorId != null) {
      reasons.add('注目のイベントです');
    }

    // カテゴリ情報
    reasons.add('${event.category}カテゴリのおすすめです');

    return reasons.join('。');
  }
}
