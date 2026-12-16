import 'dart:async';

import 'package:dio/dio.dart';

/// API 呼び出しの失敗を表す例外。画面は `code` で分岐し、`message` を表示する。
/// コードは api_contract 1.8 に準拠。通信不可は `NETWORK`。
class ApiException implements Exception {
  const ApiException({required this.code, required this.message, this.status});

  /// 機械判定用コード(`VALIDATION_ERROR` `UNAUTHORIZED` `NETWORK` など)。
  final String code;

  /// ユーザーに見せてよい日本語メッセージ。
  final String message;

  /// HTTP ステータス。ネットワーク断では null。
  final int? status;

  static const String network = 'NETWORK';
  static const String invalidResponse = 'INVALID_RESPONSE';
  static const String duplicateReservation = 'DUPLICATE_RESERVATION';

  bool get isNetwork => code == network;

  /// 認証情報そのものをサーバーが拒否した(再試行しても無駄な)4xx。429 は含めない。
  bool get isClientRejection {
    final s = status;
    return s != null && s >= 400 && s < 500 && s != 429;
  }

  /// コード→既定メッセージ(api_contract 1.8)。
  static String defaultMessage(String code) => switch (code) {
    'VALIDATION_ERROR' => '入力内容を確認してください',
    'UNAUTHORIZED' => '認証に失敗しました。もう一度お試しください',
    'FORBIDDEN' => 'この操作はできません',
    'NOT_FOUND' => '見つかりませんでした',
    'CONFLICT' => '操作が競合しました。内容を確認してください',
    duplicateReservation => 'すでに予定に入れています',
    'RATE_LIMITED' => '時間をおいて再試行してください',
    network => 'ネットワークに接続できません。通信状況を確認してください',
    _ => '通信に失敗しました',
  };

  /// 任意のエラーから表示用メッセージを得る。
  static String messageOf(Object error) =>
      error is ApiException ? error.message : defaultMessage('INTERNAL_ERROR');

  /// サーバーの `error.message` を優先するコード(入力内容に即した文言が来るもの)。
  /// `RATE_LIMITED` は引き継ぎコードの入力の失敗が続いたときの案内(サーバーの文言)を出すため。
  /// 本文に `error.message` が無い 429(API Gateway の制限など)は既定の文言になる。
  static const _serverMessageCodes = {
    'VALIDATION_ERROR',
    'CONFLICT',
    duplicateReservation,
    'RATE_LIMITED',
  };

  factory ApiException.fromDio(DioException e) {
    final response = e.response;
    if (response == null) {
      return ApiException(code: network, message: defaultMessage(network));
    }
    final status = response.statusCode;
    String? code;
    String? serverMessage;
    final body = response.data;
    if (body is Map && body['error'] is Map) {
      final err = body['error'] as Map;
      code = err['code'] as String?;
      serverMessage = err['message'] as String?;
    }
    code ??= _codeForStatus(status);
    final useServer =
        _serverMessageCodes.contains(code) &&
        serverMessage != null &&
        serverMessage.isNotEmpty;
    return ApiException(
      code: code,
      message: useServer ? serverMessage : defaultMessage(code),
      status: status,
    );
  }

  static String _codeForStatus(int? status) => switch (status) {
    400 => 'VALIDATION_ERROR',
    401 => 'UNAUTHORIZED',
    403 => 'FORBIDDEN',
    404 => 'NOT_FOUND',
    409 => 'CONFLICT',
    429 => 'RATE_LIMITED',
    _ => 'INTERNAL_ERROR',
  };

  @override
  String toString() => 'ApiException($code, status: $status, $message)';
}

/// repository 内で API 呼び出しを包み、失敗を [ApiException] に統一する。
Future<T> guardApi<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  } on ApiException {
    rethrow;
  } on FormatException {
    throw _invalidResponse();
  } on TypeError {
    throw _invalidResponse();
  }
}

ApiException _invalidResponse() => ApiException(
  code: ApiException.invalidResponse,
  message: ApiException.defaultMessage(ApiException.invalidResponse),
);
