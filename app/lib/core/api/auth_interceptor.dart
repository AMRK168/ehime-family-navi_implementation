import 'package:dio/dio.dart';

import '../storage/secure_storage.dart';

/// Bearer トークンの付与と、401 時の「更新→1回だけ再試行」(api_contract 1.2)。
///
/// - `/auth/*` にはトークンを付けず、401 でも再試行しない。
/// - 再試行したリクエストには印を付け、2回目の401はそのままエラーにする(無限ループ防止)。
/// - 並行して複数の401が来ても、更新は [renewAccessToken] 側で1本にまとまる。
/// - 他のリクエストが先に更新済み(保存中のトークンが送信時と違う)なら、更新せずそれで再試行する。
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.dio,
    required this.store,
    required this.renewAccessToken,
  });

  final Dio dio;
  final SecureStore store;

  /// 新しいアクセストークンを返す(refresh→失敗なら guest 再発行)。得られなければ null。
  final Future<String?> Function() renewAccessToken;

  static const _retriedKey = 'authRetried';

  bool _isAuthPath(RequestOptions options) => options.path.startsWith('/auth/');

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isAuthPath(options)) {
      final token = await store.readAccessToken();
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    final shouldRetry =
        err.response?.statusCode == 401 &&
        !_isAuthPath(request) &&
        request.extra[_retriedKey] != true;
    if (!shouldRetry) {
      handler.next(err);
      return;
    }

    try {
      final stored = await store.readAccessToken();
      final sent = request.headers['Authorization'];
      final token = (stored != null && sent != 'Bearer $stored')
          ? stored
          : await renewAccessToken();
      if (token == null) {
        handler.next(err);
        return;
      }
      request.extra[_retriedKey] = true;
      request.headers['Authorization'] = 'Bearer $token';
      handler.resolve(await dio.fetch<dynamic>(request));
    } on DioException catch (e) {
      handler.next(e);
    } on Object {
      handler.next(err);
    }
  }
}
