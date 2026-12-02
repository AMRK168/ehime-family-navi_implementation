/// ユーザーアカウント種別
enum AccountType {
  consumer('ユーザー（一般）'),
  regionalBusiness('地域事業者'),
  specialBusiness('特殊事業者'),
  education('教育機関');

  final String label;
  const AccountType(this.label);
}

/// 事業者ティア（地域事業者のみ適用）
enum AccountTier {
  tier1('Tier 1'),
  tier2('Tier 2'),
  tier3('Tier 3'),
  tier4('Tier 4');

  final String label;
  const AccountTier(this.label);
}

/// 事業者申請ステータス
enum BusinessStatus {
  pending('審査中'),
  approved('承認済み'),
  rejected('却下');

  final String label;
  const BusinessStatus(this.label);
}

/// アカウントモード（個人 / 職場・学校）
enum AccountMode {
  personal('個人アカウント'),
  workplace('職場・学校アカウント');

  final String label;
  const AccountMode(this.label);
}

/// ユーザーアカウント
/// 個人認証の単位。1人が複数グループに所属可能。
/// account_type / tier / business_status / account_mode で種別・状態を管理する。
class UserAccount {
  final String userId;
  final String displayName;
  final List<String> groupIds;
  final AccountType accountType;
  final AccountTier? tier;
  final BusinessStatus? businessStatus;
  final AccountMode accountMode;

  const UserAccount({
    required this.userId,
    required this.displayName,
    required this.groupIds,
    this.accountType = AccountType.consumer,
    this.tier,
    this.businessStatus,
    this.accountMode = AccountMode.personal,
  });

  UserAccount copyWith({
    String? userId,
    String? displayName,
    List<String>? groupIds,
    AccountType? accountType,
    AccountTier? tier,
    BusinessStatus? businessStatus,
    AccountMode? accountMode,
  }) {
    return UserAccount(
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      groupIds: groupIds ?? this.groupIds,
      accountType: accountType ?? this.accountType,
      tier: tier ?? this.tier,
      businessStatus: businessStatus ?? this.businessStatus,
      accountMode: accountMode ?? this.accountMode,
    );
  }

  /// アカウント種別に対応するバッジ絵文字を返す
  String get statusBadge {
    if (businessStatus == BusinessStatus.pending) return '⏳';
    switch (accountType) {
      case AccountType.consumer:
        return '🟢';
      case AccountType.regionalBusiness:
        return '🟠';
      case AccountType.specialBusiness:
        return '🟣';
      case AccountType.education:
        return '🔵';
    }
  }

  /// ステータスラベル（バッジ + 種別名）
  String get statusLabel {
    if (businessStatus == BusinessStatus.pending) return '⏳ 申請審査中';
    return '$statusBadge ${accountType.label}';
  }
}
