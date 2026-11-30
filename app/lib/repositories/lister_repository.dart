import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../core/api/api_response.dart';
import '../models/event.dart';
import '../models/event_submission.dart';
import '../models/lister_code.dart';

/// 掲載者コードと掲載管理API(api_contract 2.4)。
class ListerRepository {
  const ListerRepository(this._dio);

  final Dio _dio;

  static const _headerName = 'X-Lister-Code';

  Options _withCode(String code) => Options(headers: {_headerName: code});

  /// `POST /lister-codes/verify`。無効・失効コードは `404 NOT_FOUND`。
  Future<ListerCode> verify(String code) => guardApi(() async {
    final res = await _dio.post<dynamic>(
      '/lister-codes/verify',
      data: {'code': code},
    );
    return ListerCode.fromJson(res.dataMap, code: code);
  });

  /// `GET /my-listings`。コード不備は `403 FORBIDDEN`(呼び出し側でコードを消してタブを隠す)。
  Future<List<Event>> myListings(String code) => guardApi(() async {
    final res = await _dio.get<dynamic>(
      '/my-listings',
      options: _withCode(code),
    );
    return res.dataList.map(Event.fromJson).toList();
  });

  /// `PUT /my-listings/{eventId}`。更新後の Event を返す。
  Future<Event> updateListing(
    String code,
    String eventId,
    ListingPatch patch,
  ) => guardApi(() async {
    final res = await _dio.put<dynamic>(
      '/my-listings/$eventId',
      data: patch.toJson(),
      options: _withCode(code),
    );
    return Event.fromJson(res.dataMap);
  });
}
