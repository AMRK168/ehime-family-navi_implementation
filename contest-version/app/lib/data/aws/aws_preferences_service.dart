import 'api_client.dart';
import '../../domain/models/user_preferences.dart';

/// プロフィール嗜好情報のAWS APIサービス
///
/// GET /users/profile/preferences — 保存済みプロフィール嗜好取得
/// PUT /users/profile/preferences — プロフィール嗜好保存/更新
class AwsPreferencesService {
  final ApiClient _client;

  AwsPreferencesService(this._client);

  /// サーバーから保存済みのプロフィール嗜好情報を取得する。
  ///
  /// API未実装（404）やエラー時は空のUserPreferencesを返す。
  Future<UserPreferences> getPreferences() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/users/profile/preferences',
        fromJson: (json) => json,
      );
      return UserPreferences.fromJson(response);
    } catch (e) {
      // API未実装時やエラー時は空のプリファレンスを返す
      return const UserPreferences();
    }
  }

  /// プロフィール嗜好情報をサーバーに保存する。
  ///
  /// 保存失敗時は例外をそのまま呼び出し元に伝搬する。
  Future<void> savePreferences(UserPreferences prefs) async {
    await _client.put<Map<String, dynamic>>(
      '/users/profile/preferences',
      data: prefs.toJson(),
      fromJson: (json) => json,
    );
  }
}
