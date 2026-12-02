import 'user_account.dart';

/// ユーザープロフィール
/// 個人アカウント / 職場・学校アカウントごとに独立したプロフィールを持つ。
class UserProfile {
  final String profileId;
  final String userId;
  final AccountMode accountMode;
  final String displayName;
  final String? avatarUrl;
  final String bio; // 100文字以内
  final bool showPostsToOthers;

  const UserProfile({
    required this.profileId,
    required this.userId,
    this.accountMode = AccountMode.personal,
    required this.displayName,
    this.avatarUrl,
    this.bio = '',
    this.showPostsToOthers = true,
  });

  UserProfile copyWith({
    String? profileId,
    String? userId,
    AccountMode? accountMode,
    String? displayName,
    String? avatarUrl,
    String? bio,
    bool? showPostsToOthers,
  }) {
    return UserProfile(
      profileId: profileId ?? this.profileId,
      userId: userId ?? this.userId,
      accountMode: accountMode ?? this.accountMode,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      showPostsToOthers: showPostsToOthers ?? this.showPostsToOthers,
    );
  }
}
