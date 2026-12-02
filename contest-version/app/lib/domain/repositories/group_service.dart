import '../models/group.dart';
import '../models/group_role.dart';
import '../models/user_account.dart';

/// グループサービスの抽象インターフェース
abstract class GroupService {
  Future<AppGroup> createGroup({
    required GroupType type,
    required String name,
    required String creatorId,
  });
  Future<String> generateInviteCode(String groupId);
  Future<void> joinGroup({
    required String userId,
    required String inviteCode,
  });
  Future<void> leaveGroup({
    required String userId,
    required String groupId,
  });
  Future<List<UserAccount>> getMembers(String groupId);
  Future<void> archiveGroup(String groupId);
  Future<void> reactivateGroup(String groupId);

  /// グループを完全に削除する（Owner権限が必要）
  Future<void> deleteGroup(String groupId);

  /// グループ名を変更する
  Future<void> renameGroup(String groupId, String newName);

  /// 新規メンバーのデフォルト階級を設定する
  Future<void> setDefaultRank(String groupId, GroupRank rank);

  /// Owner権限を別のメンバーに譲渡する
  Future<void> transferOwnership({
    required String groupId,
    required String currentOwnerId,
    required String newOwnerId,
  });
}
