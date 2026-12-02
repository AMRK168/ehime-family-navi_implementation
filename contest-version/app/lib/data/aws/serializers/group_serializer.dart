import '../../../domain/models/group.dart';

/// AppGroup の JSON シリアライザ
class GroupSerializer {
  static AppGroup fromJson(Map<String, dynamic> json) {
    return AppGroup(
      groupId: json['group_id'] as String,
      type: GroupType.values.byName(json['type'] as String),
      name: json['name'] as String,
      memberIds: (json['member_ids'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      adminId: json['admin_id'] as String?,
      inviteCode: json['invite_code'] as String,
      status: GroupStatus.values.byName(json['status'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  static Map<String, dynamic> toJson(AppGroup group) {
    return {
      'group_id': group.groupId,
      'type': group.type.name,
      'name': group.name,
      'member_ids': group.memberIds,
      'admin_id': group.adminId,
      'invite_code': group.inviteCode,
      'status': group.status.name,
      'created_at': group.createdAt.toUtc().toIso8601String(),
    };
  }
}
