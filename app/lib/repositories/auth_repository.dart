import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../core/api/api_response.dart';
import '../models/auth_tokens.dart';

/// 認証API(api_contract 2.1)。通常は `SessionService` が使う。画面は直接呼ばない。
class AuthRepository {
  const AuthRepository(this._dio);

  final Dio _dio;

  /// `POST /auth/guest`。ゲストを新規発行する。
  Future<AuthTokens> issueGuest() => guardApi(() async {
    final res = await _dio.post<dynamic>('/auth/guest', data: const {});
    return AuthTokens.fromJson(res.dataMap);
  });

  /// `POST /auth/refresh`。失効していれば `401 UNAUTHORIZED`。
  Future<AccessTokenGrant> refresh(String refreshToken) => guardApi(() async {
    final res = await _dio.post<dynamic>(
      '/auth/refresh',
      data: {'refreshToken': refreshToken},
    );
    return AccessTokenGrant.fromJson(res.dataMap);
  });
}
