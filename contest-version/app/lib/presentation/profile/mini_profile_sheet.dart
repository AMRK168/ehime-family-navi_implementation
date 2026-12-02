import 'package:flutter/material.dart';

import '../../domain/models/group_role.dart';
import '../../domain/models/user_account.dart';
import '../profile/user_profile_screen.dart';

/// グループチャット内のメッセージ送信者アイコンタップで表示するミニプロフィール
/// BottomSheet として表示する。
class MiniProfileSheet extends StatelessWidget {
  final String userId;
  final String displayName;
  final String? avatarUrl;
  final String bio;
  final AccountType accountType;

  /// 閲覧者の職場ロール（null＝一般グループ、制限なし）
  final WorkplaceRole? viewerRole;

  /// 対象者の職場ロール
  final WorkplaceRole? targetRole;

  const MiniProfileSheet({
    super.key,
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    this.bio = '',
    this.accountType = AccountType.consumer,
    this.viewerRole,
    this.targetRole,
  });

  /// BottomSheet表示用ヘルパー
  static void show(
    BuildContext context, {
    required String userId,
    required String displayName,
    String? avatarUrl,
    String bio = '',
    AccountType accountType = AccountType.consumer,
    WorkplaceRole? viewerRole,
    WorkplaceRole? targetRole,
  }) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => MiniProfileSheet(
        userId: userId,
        displayName: displayName,
        avatarUrl: avatarUrl,
        bio: bio,
        accountType: accountType,
        viewerRole: viewerRole,
        targetRole: targetRole,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSeeFullProfile = _canViewProfile();
    final canSeeBadge = _canSeeBadge();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ドラッグハンドル
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),

          // アイコン
          CircleAvatar(
            radius: 36,
            backgroundColor: Colors.grey.shade300,
            backgroundImage:
                avatarUrl != null ? NetworkImage(avatarUrl!) : null,
            child: avatarUrl == null
                ? const Icon(Icons.person, size: 36, color: Colors.white)
                : null,
          ),
          const SizedBox(height: 12),

          // 表示名
          Text(
            displayName,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 4),

          // 一言
          if (bio.isNotEmpty)
            Text(
              bio,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 8),

          // バッジ（閲覧者ロールがviewerの場合は非表示）
          if (canSeeBadge) _buildBadgeChip(context),
          const SizedBox(height: 16),

          // 「投稿を見る」ボタン（閲覧権限がある場合のみ）
          if (canSeeFullProfile)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.article),
                label: const Text('投稿を見る'),
                onPressed: () {
                  Navigator.pop(context); // BottomSheetを閉じる
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => UserProfileScreen(
                        userId: userId,
                        displayName: displayName,
                        avatarUrl: avatarUrl,
                        bio: bio,
                        accountType: accountType,
                      ),
                    ),
                  );
                },
              ),
            )
          else
            const Text(
              'このユーザーの投稿は閲覧できません',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildBadgeChip(BuildContext context) {
    String badge;
    Color color;
    switch (accountType) {
      case AccountType.consumer:
        badge = '🟢 ユーザー';
        color = Colors.green;
      case AccountType.regionalBusiness:
        badge = '🟠 地域事業者';
        color = Colors.orange;
      case AccountType.specialBusiness:
        badge = '🟣 特殊事業者';
        color = Colors.purple;
      case AccountType.education:
        badge = '🔵 教育機関';
        color = Colors.blue;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        badge,
        style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }

  /// 職場グループの閲覧制限判定
  bool _canViewProfile() {
    // 一般グループ（ロール未設定）は制限なし
    if (viewerRole == null) return true;
    switch (viewerRole!) {
      case WorkplaceRole.admin:
        return true;
      case WorkplaceRole.member:
        // メンバーは管理者の投稿ページ遷移不可
        return targetRole != WorkplaceRole.admin;
      case WorkplaceRole.viewer:
        return false;
    }
  }

  /// バッジ表示可否
  bool _canSeeBadge() {
    if (viewerRole == null) return true;
    return viewerRole != WorkplaceRole.viewer;
  }
}
