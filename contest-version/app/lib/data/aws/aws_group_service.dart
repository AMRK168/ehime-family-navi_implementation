import '../../domain/models/group.dart';
import '../../domain/models/group_role.dart';
import '../../domain/models/user_account.dart';
import '../../domain/repositories/group_service.dart';
import 'api_client.dart';

/// AWS API Gateway経由でRDS PostgreSQLのグループデータにアクセスする実装。
///
/// 【データフロー】
/// Flutter App → ApiClient(Dio) → API Gateway → Lambda groups.js → RDS PostgreSQL
class AwsGroupService implements GroupService {
  final ApiClient _apiClient;

  /// ローカルキャッシュ（APIから取得したグループ一覧）
  List<AppGroup> _groups = [];

  /// グループごとのデフォルト階級（ローカル管理）
  final Map<String, GroupRank> _defaultRanks = {};

  /// 初回ロード済みフラグ
  bool _loaded = false;

  AwsGroupService(this._apiClient);

  /// UI互換: 全グループ一覧（キャッシュ済み）
  List<AppGroup> get allGroups => List.unmodifiable(_groups);

  /// UI互換: デフォルト階級取得
  GroupRank getDefaultRank(String groupId) {
    return _defaultRanks[groupId] ?? GroupRank.member;
  }

  /// UI互換: 保存されたグループリストで上書き（復元用）
  void restoreFromList(List<AppGroup> groups) {
    _groups = List.from(groups);
    _loaded = true;
  }

  /// UI互換: グループリセット
  void resetGroups() {
    _groups.clear();
    _defaultRanks.clear();
    _loaded = false;
  }

  /// サーバーからグループ一覧をフェッチしてキャッシュ更新
  Future<void> fetchGroups() async {
    try {
      final response = await _apiClient.get<Map<String, dynamic>>('/admin/groups');
      final groupsJson = response['groups'] as List<dynamic>? ?? [];
      _groups = groupsJson.map((json) => _parseGroup(json as Map<String, dynamic>)).toList();
      _loaded = true;
    } catch (e) {
      // エラー時はキャッシュを維持
    }
  }

  @override
  Future<AppGroup> createGroup({
    required GroupType type,
    required String name,
    required String creatorId,
  }) async {
    final response = await _apiClient.post<Map<String, dynamic>>(
      '/groups',
      data: {
        'type': type == GroupType.family ? 'family' : 'general',
        'name': name,
        'creator_id': creatorId,
      },
    );

    final group = AppGroup(
      groupId: response['group_id'] as String,
      type: type,
      name: name,
      memberIds: [creatorId],
      inviteCode: response['invite_code'] as String? ?? '',
      status: GroupStatus.active,
      createdAt: DateTime.now(),
    );

    _groups.add(group);
    return group;
  }

  @override
  Future<String> generateInviteCode(String groupId) async {
    final response = await _apiClient.post<Map<String, dynamic>>(
      '/groups/$groupId/invite',
    );
    return response['invite_code'] as String? ?? '';
  }

  @override
  Future<void> joinGroup({
    required String userId,
    required String inviteCode,
  }) async {
    final response = await _apiClient.post<Map<String, dynamic>>(
      '/groups/join',
      data: {
        'invite_code': inviteCode,
        'user_id': userId,
      },
    );

    final groupId = response['group_id'] as String?;
    if (groupId != null) {
      // ローカルキャッシュを更新
      final idx = _groups.indexWhere((g) => g.groupId == groupId);
      if (idx != -1) {
        // 既存グループ: memberIdsのみ更新
        final g = _groups[idx];
        if (!g.memberIds.contains(userId)) {
          _groups[idx] = g.copyWith(memberIds: [...g.memberIds, userId]);
        }
      } else {
        // ★修正: 新規グループをキャッシュに追加
        final groupData = response['group'] as Map<String, dynamic>?;
        if (groupData != null) {
          final newGroup = _parseGroup(groupData);
          // userIdがmemberIdsに含まれていることを確認
          if (!newGroup.memberIds.contains(userId)) {
            _groups.add(newGroup.copyWith(memberIds: [...newGroup.memberIds, userId]));
          } else {
            _groups.add(newGroup);
          }
        } else {
          // レスポンスにgroup詳細がない場合はfetchGroupsで同期
          await fetchGroups();
        }
      }
    }
  }

  @override
  Future<void> leaveGroup({
    required String userId,
    required String groupId,
  }) async {
    await _apiClient.put<Map<String, dynamic>>(
      '/groups/$groupId/leave',
    );

    // ローカルキャッシュ更新
    final idx = _groups.indexWhere((g) => g.groupId == groupId);
    if (idx != -1) {
      final g = _groups[idx];
      _groups[idx] = g.copyWith(
        memberIds: g.memberIds.where((id) => id != userId).toList(),
      );
    }
  }

  @override
  Future<List<UserAccount>> getMembers(String groupId) async {
    final response = await _apiClient.get<Map<String, dynamic>>(
      '/groups/$groupId/members',
    );
    final members = response['members'] as List<dynamic>? ?? [];
    return members.map((m) {
      final map = m as Map<String, dynamic>;
      return UserAccount(
        userId: map['id'] as String? ?? '',
        displayName: map['display_name'] as String? ?? '',
        groupIds: [groupId],
      );
    }).toList();
  }

  @override
  Future<void> archiveGroup(String groupId) async {
    await _apiClient.put<Map<String, dynamic>>('/groups/$groupId/archive');
    final idx = _groups.indexWhere((g) => g.groupId == groupId);
    if (idx != -1) {
      _groups[idx] = _groups[idx].copyWith(status: GroupStatus.archived);
    }
  }

  @override
  Future<void> reactivateGroup(String groupId) async {
    await _apiClient.put<Map<String, dynamic>>('/groups/$groupId/reactivate');
    final idx = _groups.indexWhere((g) => g.groupId == groupId);
    if (idx != -1) {
      _groups[idx] = _groups[idx].copyWith(status: GroupStatus.active);
    }
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    await _apiClient.delete<Map<String, dynamic>>('/groups/$groupId');
    _groups.removeWhere((g) => g.groupId == groupId);
  }

  @override
  Future<void> renameGroup(String groupId, String newName) async {
    // ローカルキャッシュを先に更新（楽観的更新）
    final idx = _groups.indexWhere((g) => g.groupId == groupId);
    if (idx != -1) {
      _groups[idx] = _groups[idx].copyWith(name: newName);
    }
    // APIに反映（エラーでもローカルは更新済み）
    try {
      await _apiClient.put<Map<String, dynamic>>(
        '/groups/$groupId/rename',
        data: {'name': newName},
      );
    } catch (_) {
      // API失敗時もローカルキャッシュは維持（オフライン対応）
    }
  }

  @override
  Future<void> setDefaultRank(String groupId, GroupRank rank) async {
    _defaultRanks[groupId] = rank;
  }

  @override
  Future<void> transferOwnership({
    required String groupId,
    required String currentOwnerId,
    required String newOwnerId,
  }) async {
    // 将来: PUT /groups/{id}/transfer-ownership
  }

  /// JSONからAppGroupをパース
  /// Lambda側がスネークケース（group_id, invite_code, created_at）で返す場合と
  /// キャメルケース（id, inviteCode, createdAt）で返す場合の両方に対応
  AppGroup _parseGroup(Map<String, dynamic> json) {
    final members = (json['members'] as List<dynamic>?)
        ?.map((m) {
          final map = m as Map<String, dynamic>;
          return map['displayName'] as String? ?? map['display_name'] as String? ?? '';
        })
        .toList() ?? [];

    return AppGroup(
      groupId: json['id'] as String? ?? json['group_id'] as String? ?? '',
      type: json['type'] == 'family' ? GroupType.family : GroupType.general,
      name: json['name'] as String? ?? '',
      memberIds: members,
      adminId: json['adminId'] as String? ?? json['admin_id'] as String?,
      inviteCode: json['inviteCode'] as String? ?? json['invite_code'] as String? ?? '',
      status: json['status'] == 'archived' ? GroupStatus.archived : GroupStatus.active,
      createdAt: _parseDateTime(json['createdAt'] ?? json['created_at']),
    );
  }

  /// 日時文字列をDateTimeにパース（null安全）
  DateTime _parseDateTime(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
