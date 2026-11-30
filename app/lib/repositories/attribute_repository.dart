import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../models/user_attribute.dart';

/// 利用者属性API(api_contract 2.6)。掲載申請の連絡先とは結合しない。
class AttributeRepository {
  const AttributeRepository(this._dio);

  final Dio _dio;

  /// `PUT /attributes`。
  Future<void> save(UserAttribute attribute) => guardApi(() async {
    await _dio.put<dynamic>('/attributes', data: attribute.toJson());
  });
}
