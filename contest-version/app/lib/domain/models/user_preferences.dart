/// ユーザープロフィール嗜好情報モデル
///
/// AIおすすめエンジンへの入力として使用される。
/// ユーザーが設定画面で入力する家族構成・住所・興味カテゴリを保持する。
class UserPreferences {
  final List<FamilyMemberPref> familyMembers;
  final String? address;
  final List<String> interests;

  const UserPreferences({
    this.familyMembers = const [],
    this.address,
    this.interests = const [],
  });

  /// すべてのフィールドが未入力かどうか
  bool get isEmpty =>
      familyMembers.isEmpty && address == null && interests.isEmpty;

  Map<String, dynamic> toJson() => {
        'family_members': familyMembers.map((m) => m.toJson()).toList(),
        'address': address,
        'interests': interests,
      };

  factory UserPreferences.fromJson(Map<String, dynamic> json) {
    return UserPreferences(
      familyMembers: ((json['family_members'] ?? []) as List)
          .map((m) => FamilyMemberPref.fromJson(m as Map<String, dynamic>))
          .toList(),
      address: json['address'] as String?,
      interests: ((json['interests'] ?? []) as List).cast<String>(),
    );
  }
}

/// 家族メンバー嗜好情報
class FamilyMemberPref {
  final String name;
  final int age;
  final String role; // parent, child, partner

  const FamilyMemberPref({
    required this.name,
    required this.age,
    required this.role,
  });

  Map<String, dynamic> toJson() => {'name': name, 'age': age, 'role': role};

  factory FamilyMemberPref.fromJson(Map<String, dynamic> json) {
    return FamilyMemberPref(
      name: json['name'] as String? ?? '',
      age: json['age'] as int? ?? 0,
      role: json['role'] as String? ?? 'child',
    );
  }
}
