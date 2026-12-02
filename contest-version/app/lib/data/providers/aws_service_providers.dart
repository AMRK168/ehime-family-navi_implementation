/// AWS基盤サービスのProvider定義
///
/// ApiClient（Dio HTTPクライアント）とAuthService（Cognito認証）の
/// Riverpod Providerを定義する。全17サービスのAWS実装がこれらの
/// 基盤Providerに依存する。
///
/// Requirements: 10.2, 10.3, 14.1
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../aws/api_client.dart';
import '../aws/auth_service.dart';
import '../aws/interceptors/auth_interceptor.dart';
import '../aws/interceptors/retry_interceptor.dart';
import '../aws/interceptors/logging_interceptor.dart';

/// SharedPreferencesプロバイダー
///
/// main.dartでoverridesによって実体を注入する。
/// AuthServiceやFeatureFlagsのランタイムロードに使用する。
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProviderはmain.dartでProviderScope.overridesを使用してください',
  );
});

/// AuthService Provider (singleton)
///
/// Cognito認証を管理するサービス。
/// ApiClientとは別のDioインスタンスを使用する（認証リクエスト自体に
/// AuthInterceptorを適用するとcircular dependencyになるため）。
///
/// Requirements: 1.1〜1.10
final authServiceProvider = Provider<AuthService>((ref) {
  final prefs = ref.read(sharedPreferencesProvider);
  // AuthService用のApiClientにはAuthInterceptorを付けない
  // （認証エンドポイント自体への通信であるため）
  final authApiClient = ApiClient();
  authApiClient.addInterceptors([
    RetryInterceptor(dio: authApiClient.dio),
    LoggingInterceptor(),
  ]);
  return AuthService(apiClient: authApiClient, prefs: prefs);
});

/// ApiClient Provider (singleton)
///
/// 全17サービスのAWS実装が使用する共通HTTPクライアント。
/// AuthInterceptor（トークン注入・リフレッシュ）、RetryInterceptor（指数バックオフ）、
/// LoggingInterceptor（ログサニタイズ）を統合する。
///
/// Requirements: 14.1, 14.3, 14.4, 14.5
final apiClientProvider = Provider<ApiClient>((ref) {
  final authService = ref.read(authServiceProvider);
  final client = ApiClient();
  client.addInterceptors([
    AuthInterceptor(
      tokenProvider: () => authService.getAccessToken(),
      tokenRefresher: () => authService.refreshToken(),
      sessionClearer: () => authService.logout(),
    ),
    RetryInterceptor(dio: client.dio),
    LoggingInterceptor(),
  ]);
  return client;
});
