import 'api_client.dart';

/// プッシュ通知サービス
///
/// FCM（Firebase Cloud Messaging）のデバイストークンをサーバーに登録・解除する。
/// 実際のFCM初期化はfirebase_messagingパッケージ追加後に有効化する。
/// 現時点ではAPIとの通信部分のスケルトンのみ提供する。
class AwsPushNotificationService {
  final ApiClient _client;

  AwsPushNotificationService(this._client);

  /// デバイストークンをサーバーに登録する
  ///
  /// POST /notifications/register エンドポイントにdevice_tokenとplatformを送信し、
  /// プッシュ通知の送信先として登録する。
  /// FCMトークン取得後またはトークンリフレッシュ時に呼び出す。
  Future<void> registerDeviceToken(String deviceToken) async {
    await _client.post<Map<String, dynamic>>(
      '/notifications/register',
      data: {'device_token': deviceToken, 'platform': 'android'},
    );
  }

  /// デバイストークンを解除する
  ///
  /// DELETE /notifications/register エンドポイントにdevice_tokenを送信し、
  /// プッシュ通知の送信先から解除する。
  /// ログアウト時やユーザーが通知をオフにした際に呼び出す。
  Future<void> unregisterDeviceToken(String deviceToken) async {
    await _client.delete<Map<String, dynamic>>(
      '/notifications/register',
      data: {'device_token': deviceToken},
    );
  }
}
