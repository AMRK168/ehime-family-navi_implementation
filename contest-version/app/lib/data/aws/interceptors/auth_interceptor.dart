import 'dart:async';

import 'package:dio/dio.dart';

/// アクセストークンを提供するコールバック型。
///
/// 有効なトークンが存在する場合はトークン文字列を返し、
/// 未認証状態の場合はnullを返す。
typedef TokenProvider = Future<String?> Function();

/// トークンリフレッシュを試行するコールバック型。
///
/// リフレッシュ成功時はtrue、失敗時はfalseを返す。
typedef TokenRefresher = Future<bool> Function();

/// リフレッシュ失敗時にセッションクリア＋ログイン画面リダイレクトを行うコールバック型。
typedef SessionClearer = Future<void> Function();

/// 認証インターセプター
///
/// Requirements 1.7: 有効なセッショントークン存在時に全APIリクエストに
/// Authorizationヘッダーを付与する。
/// Requirements 1.8: トークン期限切れ時にユーザー操作なしでリフレッシュを試行する。
/// Requirements 1.9: リフレッシュ失敗時にローカルセッションデータをクリアし、
/// ログイン画面にリダイレクトする。
class AuthInterceptor extends Interceptor {
  final TokenProvider _tokenProvider;
  final TokenRefresher _tokenRefresher;
  final SessionClearer? _sessionClearer;

  /// リトライ時にリクエストを再送するためのDioインスタンス。
  /// 元のDioインスタンスのhttpClientAdapterを共有するために外部から注入する。
  final Dio? _dio;

  /// 同時リフレッシュ防止用のCompleter。
  /// リフレッシュが進行中の場合、後続の401レスポンスはこのCompleterを待つ。
  Completer<bool>? _refreshCompleter;

  /// AuthInterceptorを作成する。
  ///
  /// [tokenProvider] アクセストークンを取得するコールバック。
  /// [tokenRefresher] トークンリフレッシュを実行するコールバック。
  /// [sessionClearer] リフレッシュ失敗時にセッションクリア＋リダイレクトを行うコールバック。
  /// [dio] リトライ時に使用するDioインスタンス（テスト時やカスタム設定時に使用）。
  AuthInterceptor({
    required TokenProvider tokenProvider,
    required TokenRefresher tokenRefresher,
    SessionClearer? sessionClearer,
    Dio? dio,
  })  : _tokenProvider = tokenProvider,
        _tokenRefresher = tokenRefresher,
        _sessionClearer = sessionClearer,
        _dio = dio;

  /// リクエスト送信前にAuthorizationヘッダーを付与する。
  ///
  /// Requirements 1.7: アクセストークンが利用可能な場合、
  /// 'Authorization: Bearer {token}' ヘッダーを追加する。
  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final token = await _tokenProvider();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = token;
      }
    } catch (_) {
      // トークン取得に失敗してもリクエストは続行する（未認証リクエストとして送信）
    }
    handler.next(options);
  }

  /// エラーレスポンス受信時にトークンリフレッシュを試行する。
  ///
  /// Requirements 1.8: 401レスポンス受信時にリフレッシュを試行し、
  /// 成功したら新しいトークンでリクエストを再送する。
  /// Requirements 1.9: リフレッシュ失敗時はセッションクリア＋エラー伝搬する。
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    // 401以外のエラーはそのまま伝搬
    if (err.response?.statusCode != 401) {
      handler.next(err);
      return;
    }

    // リフレッシュを試行
    final refreshSuccess = await _attemptTokenRefresh();

    if (refreshSuccess) {
      // リフレッシュ成功: 新しいトークンでリクエストを再送
      try {
        final token = await _tokenProvider();
        final options = err.requestOptions;

        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = token;
        }

        // 提供されたDioインスタンスまたは新規インスタンスでリトライ
        final retryDio = _dio ?? Dio();
        final response = await retryDio.fetch(options);

        handler.resolve(response);
      } on DioException catch (retryError) {
        handler.next(retryError);
      }
    } else {
      // リフレッシュ失敗: セッションクリア＋エラー伝搬
      if (_sessionClearer != null) {
        try {
          await _sessionClearer();
        } catch (_) {
          // セッションクリア中のエラーは無視して、元のエラーを伝搬する
        }
      }
      handler.next(err);
    }
  }

  /// トークンリフレッシュを試行する。
  ///
  /// 複数の401レスポンスが同時に発生した場合でも、
  /// リフレッシュは1回だけ実行される（mutex/lock パターン）。
  Future<bool> _attemptTokenRefresh() async {
    // 既にリフレッシュが進行中の場合は、その結果を待つ
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    // 新しいリフレッシュを開始
    _refreshCompleter = Completer<bool>();

    try {
      final result = await _tokenRefresher();
      _refreshCompleter!.complete(result);
      return result;
    } catch (_) {
      _refreshCompleter!.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }
}
