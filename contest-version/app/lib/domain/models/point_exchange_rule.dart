/// ポイント交換ルールモデル
/// ユーザーが保有ポイントと交換できる特典の定義を表す。
/// 例: "1日乗車券", "スポットA割引", "プレミアムAI提案"
class PointExchangeRule {
  /// 交換ルールの一意識別子
  final String exchangeId;

  /// 交換ルールの表示名（例: "1日乗車券", "スポットA割引"）
  final String name;

  /// 交換に必要なポイント数
  final int requiredPoints;

  /// カテゴリ（"transport" / "spot_discount" / "premium_ai"）
  final String category;

  /// 有効状態（falseの場合は交換不可）
  final bool isActive;

  const PointExchangeRule({
    required this.exchangeId,
    required this.name,
    required this.requiredPoints,
    required this.category,
    this.isActive = true,
  });

  /// JSON形式にシリアライズ
  Map<String, dynamic> toJson() => {
        'exchangeId': exchangeId,
        'name': name,
        'requiredPoints': requiredPoints,
        'category': category,
        'isActive': isActive,
      };

  /// JSONからデシリアライズ
  factory PointExchangeRule.fromJson(Map<String, dynamic> json) {
    return PointExchangeRule(
      exchangeId: json['exchangeId'] as String,
      name: json['name'] as String,
      requiredPoints: json['requiredPoints'] as int,
      category: json['category'] as String,
      isActive: json['isActive'] as bool? ?? true,
    );
  }
}
