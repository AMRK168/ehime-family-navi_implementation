import '../../domain/models/reservation.dart';
import 'api_client.dart';

/// イベント予約サービスのAWS API実装
///
/// 予約作成・一覧取得・キャンセル・カレンダー表示用データ取得を担当する。
/// 認証ヘッダーは ApiClient（AuthInterceptor）が自動付与するため、
/// リクエストボディに user_id は不要。
class AwsReservationService {
  final ApiClient _client;

  AwsReservationService(this._client);

  /// 予約作成
  ///
  /// POST /reservations
  /// [eventId] 予約対象のイベントID
  /// [reservedDate] ユーザーが指定する参加予定日（YYYY-MM-DD形式）
  Future<Reservation> createReservation({
    required String eventId,
    required String reservedDate,
  }) async {
    final response = await _client.post<Map<String, dynamic>>(
      '/reservations',
      data: {
        'event_id': eventId,
        'reserved_date': reservedDate,
      },
      fromJson: (json) => json,
    );
    return Reservation.fromJson(response);
  }

  /// 自分の予約一覧取得
  ///
  /// GET /reservations?status={status}
  /// [status] 'active' / 'cancelled' / 'all'（デフォルト: active）
  Future<List<ReservationWithEvent>> getReservations({
    String status = 'active',
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/reservations',
      queryParameters: {'status': status},
      fromJson: (json) => json,
    );
    final items = response['items'] as List<dynamic>? ?? [];
    return items
        .map((item) =>
            ReservationWithEvent.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  /// 予約キャンセル
  ///
  /// DELETE /reservations/{reservationId}
  Future<void> cancelReservation(String reservationId) async {
    await _client.delete<Map<String, dynamic>>(
      '/reservations/$reservationId',
      fromJson: (json) => json,
    );
  }

  /// カレンダー表示用データ取得（月単位）
  ///
  /// GET /reservations/calendar?month={YYYY-MM}
  /// 予約がある日のみキーが含まれるMapを返す。
  Future<Map<String, List<CalendarReservation>>> getCalendar({
    required String month,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/reservations/calendar',
      queryParameters: {'month': month},
      fromJson: (json) => json,
    );
    final dates = response['dates'] as Map<String, dynamic>? ?? {};
    return dates.map((date, items) {
      final list = (items as List<dynamic>)
          .map((item) =>
              CalendarReservation.fromJson(item as Map<String, dynamic>))
          .toList();
      return MapEntry(date, list);
    });
  }
}
