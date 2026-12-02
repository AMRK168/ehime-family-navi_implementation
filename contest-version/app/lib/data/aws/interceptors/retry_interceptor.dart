import 'package:dio/dio.dart';

import '../aws_config.dart';

/// リトライ回数を追跡するためのrequestOptions.extraキー
const String _retryCountKey = 'retryCount';

/// Transientエラー時に指数バックオフでリトライするインターセプター
///
/// Requirements 14.3: ネットワークリクエストがtransientエラー（タイムアウト、5xx）で
/// 失敗した場合、最大2回まで指数バックオフ（1秒、2秒）でリトライする。
/// 4xxエラーはリトライせず即時伝搬する。
class RetryInterceptor extends Interceptor {
  /// リトライ最大回数
  final int maxRetries;

  /// バックオフ基本遅延（指数バックオフの起点）
  final Duration baseDelay;

  /// Dioインスタンス（リトライ時のリクエスト再送に使用）
  final Dio dio;

  /// コンストラクタ
  ///
  /// [maxRetries] リトライ最大回数。デフォルトは [AwsConfig.maxRetries] (2)。
  /// [baseDelay] バックオフ基本遅延。デフォルトは [AwsConfig.retryBaseDelay] (1秒)。
  /// [dio] リトライ時のリクエスト再送に使用するDioインスタンス。
  RetryInterceptor({
    required this.dio,
    int? maxRetries,
    Duration? baseDelay,
  })  : maxRetries = maxRetries ?? AwsConfig.maxRetries,
        baseDelay = baseDelay ?? AwsConfig.retryBaseDelay;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (!_isRetryable(err)) {
      // 4xxエラーやnon-transientエラーはリトライせず即時伝搬
      return handler.next(err);
    }

    final requestOptions = err.requestOptions;
    final retryCount = _getRetryCount(requestOptions);

    if (retryCount >= maxRetries) {
      // リトライ上限に達した場合はエラーを伝搬
      return handler.next(err);
    }

    // リトライカウントを更新
    final nextRetryCount = retryCount + 1;
    requestOptions.extra[_retryCountKey] = nextRetryCount;

    // 指数バックオフで待機: baseDelay * 2^retryCount (1s, 2s)
    final delay = baseDelay * (1 << retryCount);
    await Future<void>.delayed(delay);

    try {
      // リクエストを再送
      final response = await dio.fetch(requestOptions);
      return handler.resolve(response);
    } on DioException catch (e) {
      // 再送も失敗した場合はonErrorが再度呼ばれるのではなく、
      // ここで再帰的にリトライを処理する
      return onError(e, handler);
    }
  }

  /// エラーがリトライ可能（transient）かどうかを判定する。
  ///
  /// リトライ対象:
  /// - DioExceptionType.connectionTimeout
  /// - DioExceptionType.receiveTimeout
  /// - DioExceptionType.sendTimeout
  /// - レスポンスのHTTPステータスが500以上（サーバーエラー）
  ///
  /// リトライ対象外:
  /// - 4xxエラー（クライアントエラー）
  /// - その他のnon-transientエラー
  bool _isRetryable(DioException err) {
    // タイムアウト系のエラー
    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout) {
      return true;
    }

    // HTTPステータスコードによる判定
    final statusCode = err.response?.statusCode;
    if (statusCode != null && statusCode >= 500) {
      return true;
    }

    return false;
  }

  /// requestOptions.extraからリトライ回数を取得する。
  int _getRetryCount(RequestOptions options) {
    final count = options.extra[_retryCountKey];
    if (count is int) {
      return count;
    }
    return 0;
  }
}
