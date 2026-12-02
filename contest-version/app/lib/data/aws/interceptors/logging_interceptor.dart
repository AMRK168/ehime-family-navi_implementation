import 'dart:developer' as developer;

import 'package:dio/dio.dart';

/// API通信のログ記録を行うインターセプター
///
/// Requirements 14.5: HTTP メソッド、URL、レスポンスステータスコード、
/// 経過時間をデバッグレベルで記録する。
/// 認証トークン・パスワード等の機密情報はログから除外する。
class LoggingInterceptor extends Interceptor {
  /// ログ出力先の名前
  static const String _logName = 'ApiClient';

  /// リクエスト開始時刻を保存するためのextraキー
  static const String _startTimeKey = '__logging_start_time__';

  /// ログ出力から除外すべきセンシティブなフィールド名
  static const Set<String> _sensitiveFields = {
    'password',
    'token',
    'refreshToken',
    'refreshtoken',
    'refresh_token',
    'accessToken',
    'accesstoken',
    'access_token',
    'secret',
  };

  /// ログ出力から除外すべきセンシティブなヘッダー名（小文字で比較）
  static const Set<String> _sensitiveHeaders = {
    'authorization',
  };

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // リクエスト開始時刻を記録
    options.extra[_startTimeKey] = DateTime.now();

    final method = options.method;
    final url = options.uri.toString();

    developer.log(
      '→ $method $url',
      name: _logName,
    );

    // リクエストボディのサニタイズログ出力
    if (options.data != null) {
      final sanitizedBody = _sanitizeBody(options.data);
      developer.log(
        '  Body: $sanitizedBody',
        name: _logName,
      );
    }

    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final options = response.requestOptions;
    final method = options.method;
    final url = options.uri.toString();
    final statusCode = response.statusCode;
    final elapsedMs = _calculateElapsedMs(options);

    developer.log(
      '← $method $url | ${statusCode ?? 'N/A'} | ${elapsedMs}ms',
      name: _logName,
    );

    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    final method = options.method;
    final url = options.uri.toString();
    final elapsedMs = _calculateElapsedMs(options);
    final errorType = err.type.name;

    developer.log(
      '✗ $method $url | ERROR: $errorType | ${elapsedMs}ms',
      name: _logName,
    );

    handler.next(err);
  }

  /// リクエスト開始時刻から経過時間（ミリ秒）を計算する。
  int _calculateElapsedMs(RequestOptions options) {
    final startTime = options.extra[_startTimeKey] as DateTime?;
    if (startTime == null) return -1;
    return DateTime.now().difference(startTime).inMilliseconds;
  }

  /// リクエストボディ内のセンシティブフィールドをサニタイズする。
  ///
  /// センシティブなフィールド（password, token, refreshToken,
  /// accessToken, secret）の値を '[REDACTED]' に置換する。
  dynamic _sanitizeBody(dynamic body) {
    if (body is Map<String, dynamic>) {
      return _sanitizeMap(body);
    }
    if (body is Map) {
      return _sanitizeMap(Map<String, dynamic>.from(body));
    }
    // Mapでない場合（文字列、リストなど）はそのまま返す
    return body;
  }

  /// Map内のセンシティブなキーの値を '[REDACTED]' に置換する。
  Map<String, dynamic> _sanitizeMap(Map<String, dynamic> map) {
    final sanitized = <String, dynamic>{};
    for (final entry in map.entries) {
      if (_isSensitiveField(entry.key)) {
        sanitized[entry.key] = '[REDACTED]';
      } else if (entry.value is Map<String, dynamic>) {
        sanitized[entry.key] = _sanitizeMap(entry.value as Map<String, dynamic>);
      } else if (entry.value is Map) {
        sanitized[entry.key] =
            _sanitizeMap(Map<String, dynamic>.from(entry.value as Map));
      } else {
        sanitized[entry.key] = entry.value;
      }
    }
    return sanitized;
  }

  /// フィールド名がセンシティブかどうかを判定する。
  ///
  /// 大文字小文字を区別せずに比較する。
  bool _isSensitiveField(String fieldName) {
    final lower = fieldName.toLowerCase();
    return _sensitiveFields.contains(lower);
  }

  /// ヘッダー名がセンシティブかどうかを判定する。
  ///
  /// 大文字小文字を区別せずに比較する。
  static bool isSensitiveHeader(String headerName) {
    return _sensitiveHeaders.contains(headerName.toLowerCase());
  }
}
