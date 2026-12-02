import 'dart:developer' as developer;

import '../../domain/models/notification_settings.dart';
import '../../domain/models/user_settings.dart';
import 'api_client.dart';

/// ユーザー設定をAWSサーバーと同期するサービス。
///
/// ローカル（SharedPreferences）での即時保存はそのまま維持し、
/// 追加でサーバーへの同期を「ベストエフォート」で行う。
/// サーバー同期が失敗しても、ローカル保存は成功しているためUXに影響しない。
///
/// 本番環境では端末変更・マルチデバイス対応のためにサーバー同期が必要。
class AwsUserSettingsService {
  final ApiClient _client;

  AwsUserSettingsService(this._client);

  /// ニックネームをサーバーに同期する。
  ///
  /// PUT /users/settings にリクエストを送信する。
  /// 失敗時はログ出力のみ（ローカル保存は既に完了しているため）。
  Future<void> syncNickname(String userId, String nickname) async {
    try {
      await _client.put<Map<String, dynamic>>(
        '/users/settings',
        data: {
          'user_id': userId,
          'nickname': nickname,
        },
      );
    } on Exception catch (e) {
      developer.log(
        'AwsUserSettingsService: nickname sync failed: $e',
        level: 900,
        name: 'UserSettingsSync',
      );
    }
  }

  /// 地域設定をサーバーに同期する。
  Future<void> syncRegion(String userId, String region) async {
    try {
      await _client.put<Map<String, dynamic>>(
        '/users/settings',
        data: {
          'user_id': userId,
          'region': region,
        },
      );
    } on Exception catch (e) {
      developer.log(
        'AwsUserSettingsService: region sync failed: $e',
        level: 900,
        name: 'UserSettingsSync',
      );
    }
  }

  /// 通知設定をサーバーに同期する。
  Future<void> syncNotificationSettings(
    String userId,
    NotificationSettings settings,
  ) async {
    try {
      await _client.put<Map<String, dynamic>>(
        '/users/notification-settings',
        data: {
          'user_id': userId,
          'frequency': settings.frequency.name,
          'day_of_week': settings.dayOfWeek,
          'time_slot': settings.timeSlot.name,
        },
      );
    } on Exception catch (e) {
      developer.log(
        'AwsUserSettingsService: notification sync failed: $e',
        level: 900,
        name: 'UserSettingsSync',
      );
    }
  }

  /// おすすめ通知頻度をサーバーに同期する。
  Future<void> syncRecommendationFrequency(
    String userId,
    NotificationFrequency frequency,
  ) async {
    try {
      await _client.put<Map<String, dynamic>>(
        '/users/settings',
        data: {
          'user_id': userId,
          'recommendation_frequency': frequency.name,
        },
      );
    } on Exception catch (e) {
      developer.log(
        'AwsUserSettingsService: recommendation frequency sync failed: $e',
        level: 900,
        name: 'UserSettingsSync',
      );
    }
  }

  /// ユーザープロフィール（表示名、bio、公開設定）をサーバーに同期する。
  Future<void> syncProfile({
    required String userId,
    required String displayName,
    required String bio,
    required bool showPostsToOthers,
  }) async {
    try {
      await _client.put<Map<String, dynamic>>(
        '/users/profile',
        data: {
          'user_id': userId,
          'display_name': displayName,
          'bio': bio,
          'show_posts_to_others': showPostsToOthers,
        },
      );
    } on Exception catch (e) {
      developer.log(
        'AwsUserSettingsService: profile sync failed: $e',
        level: 900,
        name: 'UserSettingsSync',
      );
    }
  }

  /// サーバーからユーザー設定を取得する（端末変更時のリストア用）。
  ///
  /// GET /users/settings で取得し、UserSettingsに変換する。
  /// 取得失敗時はnullを返す（ローカル設定で継続）。
  Future<UserSettings?> fetchSettings(String userId) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/users/settings',
        queryParameters: {'user_id': userId},
      );

      return UserSettings(
        nickname: response['nickname'] as String? ?? '',
        region: response['region'] as String? ?? '',
        recommendationFrequency: _parseFrequency(
          response['recommendation_frequency'] as String?,
        ),
      );
    } on Exception {
      return null;
    }
  }

  NotificationFrequency _parseFrequency(String? value) {
    switch (value) {
      case 'weekly':
        return NotificationFrequency.weekly;
      case 'biweekly':
        return NotificationFrequency.biweekly;
      case 'off':
        return NotificationFrequency.off;
      default:
        return NotificationFrequency.weekly;
    }
  }
}
