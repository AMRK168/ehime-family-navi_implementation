import '../../../domain/models/sponsor.dart';

/// Sponsor の JSON シリアライザ
class SponsorSerializer {
  static Sponsor fromJson(Map<String, dynamic> json) {
    return Sponsor(
      id: json['id'] as String,
      companyName: json['company_name'] as String,
      rank: SponsorRank.values.byName(json['rank'] as String),
      enablePointReward: json['enable_point_reward'] as bool,
      isActive: json['is_active'] as bool,
      regionId: json['region_id'] as String,
    );
  }

  static Map<String, dynamic> toJson(Sponsor sponsor) {
    return {
      'id': sponsor.id,
      'company_name': sponsor.companyName,
      'rank': sponsor.rank.name,
      'enable_point_reward': sponsor.enablePointReward,
      'is_active': sponsor.isActive,
      'region_id': sponsor.regionId,
    };
  }
}
