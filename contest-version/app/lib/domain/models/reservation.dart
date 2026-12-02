/// 予約データモデル（作成レスポンス用）
class Reservation {
  final String reservationId;
  final String eventId;
  final String reservedDate;
  final String status;
  final DateTime createdAt;

  const Reservation({
    required this.reservationId,
    required this.eventId,
    required this.reservedDate,
    required this.status,
    required this.createdAt,
  });

  factory Reservation.fromJson(Map<String, dynamic> json) {
    return Reservation(
      reservationId: json['reservation_id'] as String,
      eventId: json['event_id'] as String,
      reservedDate: json['reserved_date'] as String,
      status: json['status'] as String? ?? 'active',
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

/// 予約一覧レスポンス用（イベント情報付き）
class ReservationWithEvent {
  final String reservationId;
  final String eventId;
  final String eventTitle;
  final String eventCategory;
  final DateTime eventDateTime;
  final String? eventAddress;
  final String reservedDate;
  final String status;
  final DateTime createdAt;

  const ReservationWithEvent({
    required this.reservationId,
    required this.eventId,
    required this.eventTitle,
    required this.eventCategory,
    required this.eventDateTime,
    this.eventAddress,
    required this.reservedDate,
    required this.status,
    required this.createdAt,
  });

  factory ReservationWithEvent.fromJson(Map<String, dynamic> json) {
    return ReservationWithEvent(
      reservationId: json['reservation_id'] as String,
      eventId: json['event_id'] as String,
      eventTitle: json['event_title'] as String? ?? '',
      eventCategory: json['event_category'] as String? ?? '',
      eventDateTime: DateTime.parse(json['event_date_time'] as String),
      eventAddress: json['event_address'] as String?,
      reservedDate: json['reserved_date'] as String,
      status: json['status'] as String? ?? 'active',
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

/// カレンダー表示用予約データ
class CalendarReservation {
  final String reservationId;
  final String eventId;
  final String title;
  final String category;
  final String? address;

  const CalendarReservation({
    required this.reservationId,
    required this.eventId,
    required this.title,
    required this.category,
    this.address,
  });

  factory CalendarReservation.fromJson(Map<String, dynamic> json) {
    return CalendarReservation(
      reservationId: json['reservation_id'] as String,
      eventId: json['event_id'] as String,
      title: json['title'] as String? ?? '',
      category: json['category'] as String? ?? '',
      address: json['address'] as String?,
    );
  }
}
