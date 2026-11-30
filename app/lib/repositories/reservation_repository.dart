import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../core/api/api_response.dart';
import '../core/util/date_codec.dart';
import '../models/reservation.dart';

/// 予約API(api_contract 2.3)。
class ReservationRepository {
  const ReservationRepository(this._dio);

  final Dio _dio;

  /// `GET /reservations`。`month` は `YYYY-MM`(省略で全件)。
  Future<List<Reservation>> list({String? month}) => guardApi(() async {
    final res = await _dio.get<dynamic>(
      '/reservations',
      queryParameters: {'month': ?month},
    );
    return res.dataList.map(Reservation.fromJson).toList();
  });

  /// `POST /reservations`。同一イベント×同日の重複は `409 DUPLICATE_RESERVATION`。
  /// `reservedDate` は開催期間内かつ掲載期限以内(違反は `400 VALIDATION_ERROR`)。
  Future<ReservationReceipt> create({
    required String eventId,
    required DateTime reservedDate,
  }) => guardApi(() async {
    final res = await _dio.post<dynamic>(
      '/reservations',
      data: {'eventId': eventId, 'reservedDate': formatYmd(reservedDate)},
    );
    return ReservationReceipt.fromJson(res.dataMap);
  });

  /// `DELETE /reservations/{id}`。
  Future<ReservationReceipt> cancel(String reservationId) => guardApi(() async {
    final res = await _dio.delete<dynamic>('/reservations/$reservationId');
    return ReservationReceipt.fromJson(res.dataMap);
  });
}
