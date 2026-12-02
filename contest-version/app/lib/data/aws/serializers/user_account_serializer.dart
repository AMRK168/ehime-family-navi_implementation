import '../../../domain/models/user_account.dart';

/// UserAccount の JSON シリアライザ
class UserAccountSerializer {
  static UserAccount fromJson(Map<String, dynamic> json) {
    return UserAccount(
      userId: json['user_id'] as String,
      displayName: json['display_name'] as String,
      groupIds: (json['group_ids'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      accountType: AccountType.values.byName(json['account_type'] as String),
      tier: json['tier'] != null
          ? AccountTier.values.byName(json['tier'] as String)
          : null,
      businessStatus: json['business_status'] != null
          ? BusinessStatus.values.byName(json['business_status'] as String)
          : null,
      accountMode: AccountMode.values.byName(json['account_mode'] as String),
    );
  }

  static Map<String, dynamic> toJson(UserAccount account) {
    return {
      'user_id': account.userId,
      'display_name': account.displayName,
      'group_ids': account.groupIds,
      'account_type': account.accountType.name,
      'tier': account.tier?.name,
      'business_status': account.businessStatus?.name,
      'account_mode': account.accountMode.name,
    };
  }
}
