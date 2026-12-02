import 'package:dio/dio.dart';

import 'aws_config.dart';

/// API通信で発生するエラーを表す例外クラス
///
/// Requirements 14.6: リトライ上限後やnon-transientエラー時に
/// リポジトリインターフェース定義の型に準拠した例外を伝搬する。
class ApiException implements Exception {
  /// HTTPステータスコード（ネットワークエラーの場合はnull）
  final int? statusCode;

  /// エラーコード（サーバー側のエラーコード体系）
  final String? errorCode;

  /// 人間可読なエラーメッセージ
  final String message;

  const ApiException({
    this.statusCode,
    this.errorCode,
    required this.message,
  });

  @override
  String toString() => 'ApiException(statusCode: $statusCode, '
      'errorCode: $errorCode, message: $message)';
}

/// レスポンスのデシリアライズに失敗した場合の例外
///
/// Requirements 14.7: rawレスポンスを露出せずにフォーマット不一致を通知する。
class ApiFormatException implements Exception {
  final String message;

  const ApiFormatException({required this.message});

  @override
  String toString() => 'ApiFormatException(message: $message)';
}

/// AWS APIとの通信を管理する共通HTTPクライアント
///
/// Requirements 14.4: Centralized HTTP configuration including base URL,
/// timeout (30 seconds), and authentication header injection.
/// Requirements 14.1: 17個の抽象リポジトリインターフェースを変更せずに実装する基盤。
class ApiClient {
  final Dio _dio;

  /// ApiClientを初期化する。
  ///
  /// [baseUrl] APIベースURL。省略時は [AwsConfig.baseUrl] を使用。
  /// [connectTimeout] 接続タイムアウト。省略時は [AwsConfig.connectTimeout]。
  /// [receiveTimeout] レスポンス受信タイムアウト。省略時は [AwsConfig.receiveTimeout]。
  /// [dio] テスト用にDioインスタンスを外部から注入可能。
  ApiClient({
    String? baseUrl,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    Dio? dio,
  }) : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? AwsConfig.baseUrl,
              connectTimeout: connectTimeout ?? AwsConfig.connectTimeout,
              receiveTimeout: receiveTimeout ?? AwsConfig.receiveTimeout,
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
            ));

  /// Dioインスタンスへの読み取り専用アクセス（テスト・デバッグ用）
  Dio get dio => _dio;

  /// インターセプターを追加する。
  ///
  /// AuthInterceptor、RetryInterceptor、LoggingInterceptor等を
  /// 後続タスク（2.2, 2.4, 2.6）で追加するために使用する。
  void addInterceptor(Interceptor interceptor) {
    _dio.interceptors.add(interceptor);
  }

  /// 複数のインターセプターを一括追加する。
  void addInterceptors(List<Interceptor> interceptors) {
    _dio.interceptors.addAll(interceptors);
  }

  /// HTTP GETリクエストを実行する。
  ///
  /// [path] APIエンドポイントのパス（baseUrlからの相対パス）。
  /// [queryParameters] クエリパラメータ。
  /// [fromJson] レスポンスJSONをT型に変換する関数。
  ///
  /// [fromJson] が指定されている場合、レスポンスデータを変換して返す。
  /// 指定されていない場合、レスポンスデータをそのまま T にキャストする。
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Map<String, dynamic> json)? fromJson,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
      );
      return _parseResponse<T>(response, fromJson);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// HTTP POSTリクエストを実行する。
  ///
  /// [path] APIエンドポイントのパス。
  /// [data] リクエストボディ。
  /// [queryParameters] クエリパラメータ。
  /// [fromJson] レスポンスJSONをT型に変換する関数。
  Future<T> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(Map<String, dynamic> json)? fromJson,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      return _parseResponse<T>(response, fromJson);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// HTTP PUTリクエストを実行する。
  ///
  /// [path] APIエンドポイントのパス。
  /// [data] リクエストボディ。
  /// [queryParameters] クエリパラメータ。
  /// [fromJson] レスポンスJSONをT型に変換する関数。
  Future<T> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(Map<String, dynamic> json)? fromJson,
  }) async {
    try {
      final response = await _dio.put<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      return _parseResponse<T>(response, fromJson);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// HTTP DELETEリクエストを実行する。
  ///
  /// [path] APIエンドポイントのパス。
  /// [queryParameters] クエリパラメータ。
  /// [data] リクエストボディ（オプション）。
  /// [fromJson] レスポンスJSONをT型に変換する関数。
  Future<T> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(Map<String, dynamic> json)? fromJson,
  }) async {
    try {
      final response = await _dio.delete<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      return _parseResponse<T>(response, fromJson);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// レスポンスデータをパースしてT型に変換する。
  T _parseResponse<T>(
    Response<dynamic> response,
    T Function(Map<String, dynamic> json)? fromJson,
  ) {
    final data = response.data;

    if (fromJson != null) {
      try {
        if (data is Map<String, dynamic>) {
          return fromJson(data);
        }
        // レスポンスがMap以外の場合（リストなど）もMapとしてラップ
        if (data is Map) {
          return fromJson(Map<String, dynamic>.from(data));
        }
        throw const ApiFormatException(
          message: 'レスポンスの形式が期待されるJSON Objectと一致しません',
        );
      } on ApiFormatException {
        rethrow;
      } catch (_) {
        // Requirements 14.7: rawレスポンスを露出せずにフォーマット不一致を報告
        throw const ApiFormatException(
          message: 'レスポンスのデシリアライズに失敗しました',
        );
      }
    }

    // fromJsonが未指定の場合、dataをそのままT型にキャスト
    if (data is T) {
      return data;
    }

    // void型の場合（deleteなど戻り値不要なケース）
    return data as T;
  }

  /// DioExceptionをApiExceptionに変換する。
  ApiException _handleDioError(DioException e) {
    final response = e.response;

    if (response != null) {
      // サーバーからのエラーレスポンスを解析
      String? errorCode;
      String message = 'リクエストが失敗しました';

      final data = response.data;
      if (data is Map<String, dynamic>) {
        final error = data['error'];
        if (error is Map<String, dynamic>) {
          errorCode = error['code'] as String?;
          message = (error['message'] as String?) ?? message;
        }
      }

      return ApiException(
        statusCode: response.statusCode,
        errorCode: errorCode,
        message: message,
      );
    }

    // ネットワークエラーやタイムアウト
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        return const ApiException(
          message: '接続がタイムアウトしました',
        );
      case DioExceptionType.receiveTimeout:
        return const ApiException(
          message: 'レスポンスの受信がタイムアウトしました',
        );
      case DioExceptionType.sendTimeout:
        return const ApiException(
          message: 'リクエストの送信がタイムアウトしました',
        );
      case DioExceptionType.connectionError:
        return const ApiException(
          message: 'ネットワーク接続エラーが発生しました',
        );
      case DioExceptionType.cancel:
        return const ApiException(
          message: 'リクエストがキャンセルされました',
        );
      default:
        return ApiException(
          message: e.message ?? '不明なエラーが発生しました',
        );
    }
  }
}
