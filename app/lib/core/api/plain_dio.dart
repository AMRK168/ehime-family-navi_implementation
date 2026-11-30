import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';

/// 共通の BaseOptions。ベースURLは [Env] からのみ読む。
BaseOptions buildBaseOptions() => BaseOptions(
  baseUrl: Env.apiBaseUrl,
  connectTimeout: const Duration(seconds: 15),
  sendTimeout: const Duration(seconds: 30),
  receiveTimeout: const Duration(seconds: 30),
  contentType: Headers.jsonContentType,
  responseType: ResponseType.json,
);

/// 認証インターセプタを持たない Dio。次の2用途だけに使う。
/// - トークン更新(`/auth/*`)。インターセプタ自身が再入しないため。
/// - S3 署名付きURLへの画像PUT。`Authorization` を付けてはならないため。
final plainDioProvider = Provider<Dio>((ref) => Dio(buildBaseOptions()));
