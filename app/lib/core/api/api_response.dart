import 'package:dio/dio.dart';

import '../../models/paged.dart';

/// 成功レスポンス(api_contract 1.5 `{data: ...}`)の取り出し。
/// 形が契約と違えば TypeError になり、`guardApi` が `INVALID_RESPONSE` に変換する。
extension ApiResponseX on Response<dynamic> {
  Map<String, dynamic> get _body => Map<String, dynamic>.from(data as Map);

  /// `data` がオブジェクトのとき。
  Map<String, dynamic> get dataMap =>
      Map<String, dynamic>.from(_body['data'] as Map);

  /// `data` が配列のとき。
  List<Map<String, dynamic>> get dataList => [
    for (final e in (_body['data'] as List<dynamic>? ?? const []))
      Map<String, dynamic>.from(e as Map),
  ];

  /// `data` + `pagination` 形式のとき。
  Paged<T> toPaged<T>(T Function(Map<String, dynamic>) fromJson) =>
      Paged.fromBody(_body, fromJson);
}
