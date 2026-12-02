import '../../../domain/models/point_reward_config.dart';
import '../../../domain/models/sponsor.dart';

/// PointRewardConfig の JSON シリアライザ
class PointRewardConfigSerializer {
  static PointRewardConfig fromJson(Map<String, dynamic> json) {
    return PointRewardConfig(
      pointsPerConversion: _mapFromJson(
        json['points_per_conversion'] as Map<String, dynamic>,
      ),
      maxDailyPoints: _mapFromJson(
        json['max_daily_points'] as Map<String, dynamic>,
      ),
    );
  }

  static Map<String, dynamic> toJson(PointRewardConfig config) {
    return {
      'points_per_conversion': _mapToJson(config.pointsPerConversion),
      'max_daily_points': _mapToJson(config.maxDailyPoints),
    };
  }

  static Map<SponsorRank, int> _mapFromJson(Map<String, dynamic> json) {
    return json.map(
      (key, value) => MapEntry(
        SponsorRank.values.byName(key),
        value as int,
      ),
    );
  }

  static Map<String, int> _mapToJson(Map<SponsorRank, int> map) {
    return map.map((key, value) => MapEntry(key.name, value));
  }
}
