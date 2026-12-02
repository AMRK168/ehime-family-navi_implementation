import '../../../domain/models/user_settings.dart';

/// WelfarePartner の JSON シリアライザ
class WelfarePartnerSerializer {
  static WelfarePartner fromJson(Map<String, dynamic> json) {
    return WelfarePartner(
      companyName: json['company_name'] as String,
      planName: json['plan_name'] as String,
      isActive: json['is_active'] as bool,
    );
  }

  static Map<String, dynamic> toJson(WelfarePartner partner) {
    return {
      'company_name': partner.companyName,
      'plan_name': partner.planName,
      'is_active': partner.isActive,
    };
  }
}

/// UserSettings の JSON シリアライザ
class UserSettingsSerializer {
  static UserSettings fromJson(Map<String, dynamic> json) {
    return UserSettings(
      colorTheme: AppColorTheme.values.byName(json['color_theme'] as String),
      brightness: AppBrightness.values.byName(json['brightness'] as String),
      defaultCheckinMethod: CheckinMethod.values.byName(
        json['default_checkin_method'] as String,
      ),
      nickname: json['nickname'] as String? ?? '',
      region: json['region'] as String? ?? '',
      welfarePartner: json['welfare_partner'] != null
          ? WelfarePartnerSerializer.fromJson(
              json['welfare_partner'] as Map<String, dynamic>,
            )
          : null,
      recommendationFrequency: NotificationFrequency.values.byName(
        json['recommendation_frequency'] as String,
      ),
    );
  }

  static Map<String, dynamic> toJson(UserSettings settings) {
    return {
      'color_theme': settings.colorTheme.name,
      'brightness': settings.brightness.name,
      'default_checkin_method': settings.defaultCheckinMethod.name,
      'nickname': settings.nickname,
      'region': settings.region,
      'welfare_partner': settings.welfarePartner != null
          ? WelfarePartnerSerializer.toJson(settings.welfarePartner!)
          : null,
      'recommendation_frequency': settings.recommendationFrequency.name,
    };
  }
}
