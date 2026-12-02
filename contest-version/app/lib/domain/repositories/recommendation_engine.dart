import '../models/event.dart';

/// おすすめ結果を表すモデルクラス
/// イベントに対するスコアとおすすめ理由を保持する。
class Recommendation {
  /// おすすめイベント
  final Event event;

  /// スコア（0.0〜1.0）
  final double score;

  /// おすすめ理由テキスト
  final String reason;

  const Recommendation({
    required this.event,
    required this.score,
    required this.reason,
  });
}

/// AIおすすめエンジンの抽象インターフェース
///
/// イベントメタデータ（カテゴリ、日付、人気度）のみを使用しておすすめイベントを選定する。
/// ユーザーの個人情報（氏名、住所、行動履歴等）は一切使用しない設計方針。
/// パラメータにユーザー個人情報を含めないことで、プライバシーを保護する。
///
/// 【拡張意図】
/// 現在はモック実装（MockRecommendationEngine）を使用しているが、
/// Phase 2でAmazon Bedrock等のAIサービスに差し替え可能な設計とする。
/// 抽象インターフェースを維持することで、実装の差し替えが容易。
abstract class RecommendationEngine {
  /// イベントメタデータのみからおすすめを生成する
  ///
  /// [events]: おすすめ候補となるイベント一覧
  /// [currentDate]: 現在日付（時期的な近さの考慮に使用）
  ///
  /// ※ユーザー個人情報パラメータは意図的に存在しない。
  /// メタデータのみでおすすめを算出する設計とし、
  /// ユーザープライバシーを保護する。
  Future<List<Recommendation>> getRecommendations({
    required List<Event> events,
    required DateTime currentDate,
  });
}
