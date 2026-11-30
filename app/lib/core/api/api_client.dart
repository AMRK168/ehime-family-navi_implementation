import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session_providers.dart';
import '../storage/secure_storage.dart';
import 'auth_interceptor.dart';
import 'plain_dio.dart';

/// アプリ唯一の API 用 Dio。ベースURLは `Env.apiBaseUrl`(`--dart-define=API_BASE_URL`)。
/// 認証付与・401 更新は [AuthInterceptor] に集約する。
/// 画面からは触らず、必ず repository 経由で使う。
final apiDioProvider = Provider<Dio>((ref) {
  final dio = Dio(buildBaseOptions());
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      store: ref.watch(secureStoreProvider),
      renewAccessToken: () =>
          ref.read(sessionServiceProvider).renewAccessToken(),
    ),
  );
  return dio;
});
