import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../core/api/api_response.dart';
import '../models/visit.dart';

/// 来訪記録API(「行ってきた」。本人のみ・非公開。api_contract 2.3b)。
class VisitRepository {
  const VisitRepository(this._dio);

  final Dio _dio;

  /// `GET /visits`。自分の来訪記録のみ。
  Future<List<Visit>> list() => guardApi(() async {
    final res = await _dio.get<dynamic>('/visits');
    return res.dataList.map(Visit.fromJson).toList();
  });

  /// `POST /visits`。`via` は経由(`recommend` `keyword` `map` `date` `list` `home_new` `direct`)。
  Future<Visit> create({required String eventId, required String via}) =>
      guardApi(() async {
        final res = await _dio.post<dynamic>(
          '/visits',
          data: {'eventId': eventId, 'via': via},
        );
        return Visit.fromJson(res.dataMap);
      });

  /// `DELETE /visits/{visitId}`。
  Future<void> remove(String visitId) => guardApi(() async {
    await _dio.delete<dynamic>('/visits/$visitId');
  });
}
