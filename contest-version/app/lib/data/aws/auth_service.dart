import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

/// 認証状態を表すenum。
///
/// UI層がauthStateChangesストリームを通じて認証状態の変化を監視し、
/// 画面遷移やUI更新を行うために使用する。
enum AuthState {
  /// ユーザーが認証済み（有効なアクセストークンが存在する）
  authenticated,

  /// ユーザーが未認証（ログアウト済みまたはセッション期限切れ）
  unauthenticated,

  /// 認証状態の確認中（トークンリフレッシュ中、セッション復元中など）
  loading,
}

/// 認証操作の結果を表すクラス。
///
/// register/loginの結果を呼び出し元に返すために使用する。
/// 成功時はトークン情報を含み、失敗時はエラー情報を含む。
class AuthResult {
  /// 操作が成功したかどうか
  final bool success;

  /// エラーコード（AUTH_INVALID_CREDENTIALS, AUTH_EMAIL_EXISTS等）
  final String? errorCode;

  /// 人間可読なエラーメッセージ
  final String? errorMessage;

  /// アクセストークン（成功時のみ）
  final String? accessToken;

  /// リフレッシュトークン（成功時のみ）
  final String? refreshToken;

  const AuthResult({
    required this.success,
    this.errorCode,
    this.errorMessage,
    this.accessToken,
    this.refreshToken,
  });

  /// 成功結果を生成するファクトリ
  factory AuthResult.successful({
    required String accessToken,
    required String refreshToken,
  }) {
    return AuthResult(
      success: true,
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  /// 失敗結果を生成するファクトリ
  factory AuthResult.failure({
    required String errorCode,
    required String errorMessage,
  }) {
    return AuthResult(
      success: false,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }
}

/// Cognito連携の認証サービス。
///
/// Requirements 1.1: パスワード複雑性要件（8文字以上、大小英字・数字・特殊文字各1つ以上）
/// Requirements 1.2: ユーザー登録＋認証トークン返却
/// Requirements 1.3: 既存メール登録拒否
/// Requirements 1.4: ログイン認証＋セッショントークン返却
/// Requirements 1.5: 不正クレデンシャル拒否
/// Requirements 1.6: アカウントロック（3回連続失敗、15分以内、5分ロック）
/// Requirements 1.10: ログアウト時の全セッショントークン無効化
class AuthService {
  final ApiClient _apiClient;
  final SharedPreferences _prefs;

  /// メモリ上のアクセストークン
  String? _accessToken;

  /// メモリ上のリフレッシュトークン
  String? _refreshToken;

  /// 認証状態変更を通知するStreamController
  final StreamController<AuthState> _authStateController =
      StreamController<AuthState>.broadcast();

  /// SharedPreferencesのキー定数
  static const String _accessTokenKey = 'auth_access_token';
  static const String _refreshTokenKey = 'auth_refresh_token';

  /// AuthServiceを作成する。
  ///
  /// [apiClient] API通信に使用するHttpクライアント。
  /// [prefs] トークン永続化に使用するSharedPreferencesインスタンス。
  AuthService({
    required ApiClient apiClient,
    required SharedPreferences prefs,
  })  : _apiClient = apiClient,
        _prefs = prefs;

  /// 認証状態の変更を通知するストリーム。
  ///
  /// UI層がこのストリームを監視し、認証状態に応じた画面遷移を行う。
  Stream<AuthState> get authStateChanges => _authStateController.stream;

  /// 現在ユーザーが認証済みかどうか。
  ///
  /// アクセストークンがメモリ上に存在する場合にtrueを返す。
  bool get isAuthenticated => _accessToken != null;

  /// 現在のアクセストークンを取得する。
  ///
  /// AuthInterceptorのTokenProviderとして使用される。
  /// 未認証状態の場合はnullを返す。
  Future<String?> getAccessToken() async {
    return _accessToken;
  }

  /// 現在のアクセストークンからユーザーID（Cognito sub）を抽出する。
  ///
  /// JWTのペイロード部分をbase64デコードして'sub'フィールドを取得する。
  /// トークンが無い場合やデコード失敗時はnullを返す。
  String? getUserId() {
    if (_accessToken == null) return null;
    try {
      final parts = _accessToken!.split('.');
      if (parts.length != 3) return null;
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final map = jsonDecode(payload) as Map<String, dynamic>;
      return map['sub'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// ユーザー登録を行う。
  ///
  /// Requirements 1.1: パスワード複雑性要件を事前検証する。
  /// Requirements 1.2: 成功時にアカウント作成＋認証トークンを返す。
  /// Requirements 1.3: 既存メール時はエラーを返す。
  ///
  /// [email] 登録メールアドレス。
  /// [password] パスワード（8文字以上、大小英字・数字・特殊文字各1つ以上）。
  Future<AuthResult> register({
    required String email,
    required String password,
  }) async {
    // パスワードバリデーション
    final validationErrors = validatePassword(password);
    if (validationErrors.isNotEmpty) {
      return AuthResult.failure(
        errorCode: 'AUTH_WEAK_PASSWORD',
        errorMessage: validationErrors.first,
      );
    }

    try {
      _authStateController.add(AuthState.loading);

      final response = await _apiClient.post<Map<String, dynamic>>(
        '/auth/register',
        data: {
          'email': email,
          'password': password,
        },
      );

      final accessToken = response['access_token'] as String?;
      final refreshToken = response['refresh_token'] as String?;

      if (accessToken == null || refreshToken == null) {
        _authStateController.add(AuthState.unauthenticated);
        return AuthResult.failure(
          errorCode: 'AUTH_INVALID_RESPONSE',
          errorMessage: 'サーバーからの応答が不正です',
        );
      }

      // トークンを保存
      await _storeTokens(accessToken: accessToken, refreshToken: refreshToken);
      _authStateController.add(AuthState.authenticated);

      return AuthResult.successful(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } on ApiException catch (e) {
      _authStateController.add(AuthState.unauthenticated);
      return AuthResult.failure(
        errorCode: e.errorCode ?? 'AUTH_REGISTER_FAILED',
        errorMessage: e.message,
      );
    }
  }

  /// ログインを行う。
  ///
  /// Requirements 1.4: 正しいクレデンシャルでセッショントークンを返す。
  /// Requirements 1.5: 不正クレデンシャルの場合エラーを返す（どちらが間違いかは明示しない）。
  /// Requirements 1.6: 3回連続失敗時のアカウントロック（サーバー側で制御）。
  ///
  /// [email] ログインメールアドレス。
  /// [password] パスワード。
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    try {
      _authStateController.add(AuthState.loading);

      final response = await _apiClient.post<Map<String, dynamic>>(
        '/auth/login',
        data: {
          'email': email,
          'password': password,
        },
      );

      final accessToken = response['id_token'] as String? ?? response['access_token'] as String?;
      final refreshToken = response['refresh_token'] as String?;

      if (accessToken == null || refreshToken == null) {
        _authStateController.add(AuthState.unauthenticated);
        return AuthResult.failure(
          errorCode: 'AUTH_INVALID_RESPONSE',
          errorMessage: 'サーバーからの応答が不正です',
        );
      }

      // トークンを保存
      await _storeTokens(accessToken: accessToken, refreshToken: refreshToken);
      _authStateController.add(AuthState.authenticated);

      return AuthResult.successful(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } on ApiException catch (e) {
      _authStateController.add(AuthState.unauthenticated);
      return AuthResult.failure(
        errorCode: e.errorCode ?? 'AUTH_LOGIN_FAILED',
        errorMessage: e.message,
      );
    }
  }

  /// ログアウトを行う。
  ///
  /// Requirements 1.10: 全セッショントークンを無効化し、ログイン画面に戻す。
  /// サーバー側にログアウトリクエストを送信し、ローカルのトークンをクリアする。
  /// サーバーリクエストが失敗しても、ローカルのセッションはクリアする。
  Future<void> logout() async {
    try {
      await _apiClient.post<dynamic>(
        '/auth/logout',
        data: {
          'refresh_token': _refreshToken,
        },
      );
    } on ApiException {
      // サーバー側のログアウトが失敗しても、ローカルセッションはクリアする
    } finally {
      await _clearSession();
      _authStateController.add(AuthState.unauthenticated);
    }
  }

  /// トークンリフレッシュを試行する。
  ///
  /// Requirements 1.8: トークン期限切れ時にユーザー操作なしでリフレッシュを行う。
  /// AuthInterceptorのTokenRefresherとして使用される。
  ///
  /// リフレッシュ成功時はtrueを返し、新しいトークンを保存する。
  /// 失敗時はfalseを返し、セッションをクリアする。
  Future<bool> refreshToken() async {
    if (_refreshToken == null) {
      return false;
    }

    try {
      final response = await _apiClient.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {
          'refresh_token': _refreshToken,
        },
      );

      final newAccessToken = response['id_token'] as String? ?? response['access_token'] as String?;
      final newRefreshToken = response['refresh_token'] as String?;

      if (newAccessToken == null) {
        await _clearSession();
        _authStateController.add(AuthState.unauthenticated);
        return false;
      }

      // 新しいトークンを保存（refreshTokenが返されない場合は既存を維持）
      await _storeTokens(
        accessToken: newAccessToken,
        refreshToken: newRefreshToken ?? _refreshToken!,
      );

      return true;
    } on ApiException {
      await _clearSession();
      _authStateController.add(AuthState.unauthenticated);
      return false;
    }
  }

  /// アプリ起動時にSharedPreferencesからセッションを復元する。
  ///
  /// 保存されたトークンが存在する場合、メモリにロードして認証済み状態にする。
  /// トークンが存在しない場合は未認証状態を通知する。
  /// NOTE: トークン有効期限は60分。復元後にAPIアクセスで401が返った場合は
  /// refreshTokenで更新を試みる（AuthInterceptorが自動処理）。
  Future<void> restoreSession() async {
    _authStateController.add(AuthState.loading);

    final accessToken = _prefs.getString(_accessTokenKey);
    final refreshToken = _prefs.getString(_refreshTokenKey);

    if (accessToken != null && refreshToken != null) {
      _accessToken = accessToken;
      _refreshToken = refreshToken;

      // リフレッシュを試行して有効なトークンを確保
      final refreshed = await this.refreshToken();
      if (refreshed) {
        _authStateController.add(AuthState.authenticated);
      } else {
        // リフレッシュ失敗 → 再ログインが必要
        await _clearSession();
        _authStateController.add(AuthState.unauthenticated);
      }
    } else {
      _authStateController.add(AuthState.unauthenticated);
    }
  }

  /// パスワードの複雑性を検証する。
  ///
  /// Requirements 1.1: パスワードは以下の要件を満たす必要がある:
  /// - 8文字以上
  /// - 大文字英字を1つ以上含む
  /// - 小文字英字を1つ以上含む
  /// - 数字を1つ以上含む
  /// - 特殊文字を1つ以上含む
  ///
  /// バリデーションエラーのリストを返す。空リストの場合はバリデーション成功。
  static List<String> validatePassword(String password) {
    final errors = <String>[];

    if (password.length < 8) {
      errors.add('パスワードは8文字以上である必要があります');
    }

    if (!password.contains(RegExp(r'[A-Z]'))) {
      errors.add('パスワードには大文字英字を1つ以上含める必要があります');
    }

    if (!password.contains(RegExp(r'[a-z]'))) {
      errors.add('パスワードには小文字英字を1つ以上含める必要があります');
    }

    if (!password.contains(RegExp(r'[0-9]'))) {
      errors.add('パスワードには数字を1つ以上含める必要があります');
    }

    if (!password.contains(RegExp(r'[!@#$%^&*()_+\-=\[\]{};:' "'" r'"\\|,.<>\/?~`]'))) {
      errors.add('パスワードには特殊文字を1つ以上含める必要があります');
    }

    return errors;
  }

  /// トークンをメモリとSharedPreferencesに保存する。
  Future<void> _storeTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    await _prefs.setString(_accessTokenKey, accessToken);
    await _prefs.setString(_refreshTokenKey, refreshToken);
  }

  /// セッションをクリアする（メモリ + SharedPreferences）。
  ///
  /// Requirements 1.9: リフレッシュ失敗時にローカルセッションデータをクリアする。
  Future<void> _clearSession() async {
    _accessToken = null;
    _refreshToken = null;
    await _prefs.remove(_accessTokenKey);
    await _prefs.remove(_refreshTokenKey);
  }

  /// リソースを解放する。
  ///
  /// AuthServiceが不要になった場合にStreamControllerを閉じる。
  void dispose() {
    _authStateController.close();
  }
}
