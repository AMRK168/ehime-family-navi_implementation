import '../../../domain/models/group_role.dart';

/// GroupMemberRole の JSON シリアライザ
class GroupMemberRoleSerializer {
  static GroupMemberRole fromJson(Map<String, dynamic> json) {
    return GroupMemberRole(
      userId: json['user_id'] as String,
      groupId: json['group_id'] as String,
      rank: GroupRank.values.byName(json['rank'] as String),
      workplaceRole: json['workplace_role'] != null
          ? WorkplaceRole.values.byName(json['workplace_role'] as String)
          : null,
      allowProfileViewFromBelow:
          json['allow_profile_view_from_below'] as bool? ?? false,
    );
  }

  static Map<String, dynamic> toJson(GroupMemberRole role) {
    return {
      'user_id': role.userId,
      'group_id': role.groupId,
      'rank': role.rank.name,
      'workplace_role': role.workplaceRole?.name,
      'allow_profile_view_from_below': role.allowProfileViewFromBelow,
    };
  }
}
