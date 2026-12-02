import '../../../domain/models/point_exchange_rule.dart';

/// PointExchangeRule の JSON シリアライザ
class PointExchangeRuleSerializer {
  static PointExchangeRule fromJson(Map<String, dynamic> json) {
    return PointExchangeRule(
      exchangeId: json['exchange_id'] as String,
      name: json['name'] as String,
      requiredPoints: json['required_points'] as int,
      category: json['category'] as String,
    );
  }

  static Map<String, dynamic> toJson(PointExchangeRule rule) {
    return {
      'exchange_id': rule.exchangeId,
      'name': rule.name,
      'required_points': rule.requiredPoints,
      'category': rule.category,
    };
  }
}
