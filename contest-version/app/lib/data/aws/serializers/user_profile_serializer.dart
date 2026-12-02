import '../../../domain/models/user_account.dart';
import '../../../domain/models/user_profile.dart';

/// UserProfile の JSON シリアライザ
class UserProfileSerializer {
  static UserProfile fromJson(Map<String, dynamic> json) {
    return UserProfile(
      profileId: json['profile_id'] as String,
      userId: json['user_id'] as String,
      accountMode: AccountMode.values.byName(json['account_mode'] as String),
      displayName: json['display_name'] as String,
      avatarUrl: json['avatar_url'] as String?,
      bio: json['bio'] as String? ?? '',
      showPostsToOthers: json['show_posts_to_others'] as bool? ?? true,
    );
  }

  static Map<String, dynamic> toJson(UserProfile profile) {
    return {
      'profile_id': profile.profileId,
      'user_id': profile.userId,
      'account_mode': profile.accountMode.name,
      'display_name': profile.displayName,
      'avatar_url': profile.avatarUrl,
      'bio': profile.bio,
      'show_posts_to_others': profile.showPostsToOthers,
    };
  }
}
