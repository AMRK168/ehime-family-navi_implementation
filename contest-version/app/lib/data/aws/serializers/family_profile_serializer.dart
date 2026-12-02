import '../../../domain/models/family_profile.dart';

/// FamilyMember の JSON シリアライザ
class FamilyMemberSerializer {
  static FamilyMember fromJson(Map<String, dynamic> json) {
    return FamilyMember(
      name: json['name'] as String,
      age: json['age'] as int,
      role: json['role'] as String,
    );
  }

  static Map<String, dynamic> toJson(FamilyMember member) {
    return {
      'name': member.name,
      'age': member.age,
      'role': member.role,
    };
  }
}

/// FamilyProfile の JSON シリアライザ
class FamilyProfileSerializer {
  static FamilyProfile fromJson(Map<String, dynamic> json) {
    return FamilyProfile(
      familyId: json['family_id'] as String,
      members: (json['members'] as List<dynamic>)
          .map((e) => FamilyMemberSerializer.fromJson(e as Map<String, dynamic>))
          .toList(),
      preferredCategories: (json['preferred_categories'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
    );
  }

  static Map<String, dynamic> toJson(FamilyProfile profile) {
    return {
      'family_id': profile.familyId,
      'members': profile.members.map(FamilyMemberSerializer.toJson).toList(),
      'preferred_categories': profile.preferredCategories,
    };
  }
}
