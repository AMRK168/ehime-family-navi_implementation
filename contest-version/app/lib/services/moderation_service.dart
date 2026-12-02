/// モデレーションの判定結果
enum ModerationResult { approved, rejected }

/// モデレーションサービスの抽象インターフェース
/// Phase 2: Amazon Comprehend + Rekognition に接続予定
/// サーバー障害時にフォールバックで「全て通す」のは有害コンテンツを許可するリスクあり。
/// 障害時は投稿を一時保留（rejected扱い）にするのが安全。
abstract class ModerationService {
  /// テキストの有害判定
  Future<ModerationResult> checkText(String text);

  /// 画像の不適切コンテンツ検出
  Future<ModerationResult> checkImage(String imageUrl);
}
