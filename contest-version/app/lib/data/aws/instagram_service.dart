import 'api_client.dart';

/// Instagram連携ステータス
enum InstagramLinkStatus {
  disconnected, // 未連携（デフォルト）
  authenticating, // 認証中
  connected, // 連携済み
  error, // エラー
}

/// Instagram連携サービス
///
/// 将来Instagram Graph APIに接続するためのインターフェース層。
/// 現時点ではスケルトン実装（認証フローのUI枠のみ）。
/// API未実装時は全メソッドが安全にフォールバックする。
///
/// エンドポイント（将来実装用・今は呼んでも404）:
/// - GET    /instagram/auth-url    — OAuth認証URL取得
/// - POST   /instagram/callback    — 認証コードでトークン交換
/// - DELETE  /instagram/disconnect  — 連携解除
/// - GET    /instagram/status      — 連携状態確認
/// - GET    /instagram/posts       — 取り込み済み投稿一覧
class InstagramService {
  final ApiClient _client;

  InstagramService(this._client);

  /// Instagram OAuth認証URLを取得する
  /// 将来: GET /instagram/auth-url → Instagram OAuth画面URLを返す
  Future<String?> getAuthUrl() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/instagram/auth-url',
        fromJson: (json) => json,
      );
      return response['auth_url'] as String?;
    } catch (e) {
      // API未実装時はnullを返す
      return null;
    }
  }

  /// OAuth認証コードを送信してトークンを取得する
  /// 将来: POST /instagram/callback → アクセストークン保存
  Future<bool> authenticate(String authCode) async {
    try {
      await _client.post<Map<String, dynamic>>(
        '/instagram/callback',
        data: {'code': authCode},
        fromJson: (json) => json,
      );
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Instagram連携を解除する
  /// 将来: DELETE /instagram/disconnect → トークン削除
  Future<void> disconnect() async {
    try {
      await _client.delete<Map<String, dynamic>>(
        '/instagram/disconnect',
        fromJson: (json) => json,
      );
    } catch (e) {
      // エラーは無視（ローカル状態はリセットする）
    }
  }

  /// 連携ステータスを確認する
  /// 将来: GET /instagram/status → 連携状態を返す
  Future<bool> checkConnectionStatus() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/instagram/status',
        fromJson: (json) => json,
      );
      return response['connected'] as bool? ?? false;
    } catch (e) {
      return false;
    }
  }

  /// Instagram投稿一覧を取得する（連携ON時のみ）
  /// 将来: GET /instagram/posts → 一時保持中の投稿一覧
  Future<List<Map<String, dynamic>>> fetchPendingPosts() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '/instagram/posts',
        fromJson: (json) => json,
      );
      return ((response['posts'] ?? []) as List).cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }
}
