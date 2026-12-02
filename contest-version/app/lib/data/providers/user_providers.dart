/// ユーザー設定・アカウント・プロフィール関連のProvider
library;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/family_profile.dart';
import '../../domain/models/notification_settings.dart';
import '../../domain/models/staff_code.dart';
import '../../domain/models/user_account.dart';
import '../../domain/models/user_profile.dart';
import '../../domain/models/user_settings.dart';
import '../aws/aws_user_settings_service.dart';
import 'aws_service_providers.dart';

/// ユーザー設定（永続化: テーマ・チェックイン方式など）
final userSettingsProvider = StateProvider<UserSettings>((ref) {
  return const UserSettings(
    colorTheme: AppColorTheme.purple,
    brightness: AppBrightness.light,
    defaultCheckinMethod: CheckinMethod.nfcTouch,
    nickname: '',
    region: '',
    welfarePartner: null,
  );
});

/// チェックインページ内での一時的な方式切り替え
final currentCheckinMethodProvider = StateProvider<CheckinMethod>((ref) {
  final settings = ref.watch(userSettingsProvider);
  return settings.defaultCheckinMethod;
});

/// 家族プロフィール
final familyProfileProvider = StateProvider<FamilyProfile>((ref) {
  return FamilyProfile(
    familyId: 'fam_001',
    members: [
      FamilyMember(name: 'お父さん', age: 40, role: 'parent'),
      FamilyMember(name: 'お母さん', age: 38, role: 'parent'),
      FamilyMember(name: '太郎', age: 10, role: 'child'),
    ],
    preferredCategories: [],
  );
});

/// 関係者コード管理（設定画面で登録）
final registeredStaffCodesProvider = StateProvider<List<StaffCode>>((ref) => []);

/// 通知設定プロバイダー
final notificationSettingsProvider = StateProvider<NotificationSettings>((ref) {
  return const NotificationSettings();
});

/// 現在のユーザーアカウント（種別・ステータス含む）
final currentUserAccountProvider = StateProvider<UserAccount>((ref) {
  return const UserAccount(
    userId: 'user_001',
    displayName: 'みかんパパ',
    groupIds: ['grp_001'],
    accountType: AccountType.consumer,
    tier: null,
    businessStatus: null,
    accountMode: AccountMode.personal,
  );
});

/// 現在のユーザープロフィール（SNSプロフィール設定用）
final currentUserProfileProvider = StateProvider<UserProfile>((ref) {
  return const UserProfile(
    profileId: 'profile_001',
    userId: 'user_001',
    accountMode: AccountMode.personal,
    displayName: 'みかんパパ',
    avatarUrl: null,
    bio: '松山在住。2児のパパです',
    showPostsToOthers: true,
  );
});

/// Instagram連携状態Provider
final instagramLinkedProvider = StateProvider<bool>((ref) => false);

/// Instagram連携アカウント名Provider
final instagramAccountNameProvider = StateProvider<String>((ref) => '');

/// ユーザー設定のAWS同期サービスProvider
final userSettingsSyncProvider = Provider<AwsUserSettingsService>((ref) {
  return AwsUserSettingsService(ref.read(apiClientProvider));
});
