import 'api_client.dart';

/// アカウント削除サービス
///
/// AWS API Gateway経由でユーザーアカウントの削除を実行する。
/// この操作は不可逆のため、UI側で十分な確認フローを経てから呼び出すこと。
class AwsAccountService {
  final ApiClient _client;

  AwsAccountService(this._client);

  /// アカウントを削除する
  ///
  /// DELETE /users/account エンドポイントを呼び出し、
  /// サーバー側でユーザーデータの論理削除を実行する。
  /// 成功後はクライアント側でローカルトークン・キャッシュを全削除すること。
  Future<void> deleteAccount() async {
    await _client.delete<Map<String, dynamic>>('/users/account');
  }
}
