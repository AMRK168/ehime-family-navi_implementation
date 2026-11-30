import '../core/util/date_codec.dart';

/// 予約(`GET /reservations` の1件。api_contract 2.3)。
class Reservation {
  const Reservation({
    required this.reservationId,
    required this.eventId,
    required this.eventTitle,
    required this.reservedDate,
    required this.status,
    this.createdAt,
  });

  final String reservationId;
  final String eventId;
  final String eventTitle;

  /// 予約日(日付のみ。ローカル日付の0時として扱う)。
  final DateTime reservedDate;

  /// `active` / `cancelled`。
  final String status;
  final DateTime? createdAt;

  bool get isActive => status == 'active';

  factory Reservation.fromJson(Map<String, dynamic> json) => Reservation(
    reservationId: json['reservationId'] as String,
    eventId: json['eventId'] as String,
    eventTitle: json['eventTitle'] as String? ?? '',
    reservedDate: parseDateTime(json['reservedDate']) ?? DateTime.now(),
    status: json['status'] as String? ?? 'active',
    createdAt: parseDateTime(json['createdAt']),
  );

  Map<String, dynamic> toJson() => {
    'reservationId': reservationId,
    'eventId': eventId,
    'eventTitle': eventTitle,
    'reservedDate': formatYmd(reservedDate),
    'status': status,
    'createdAt': toApiDateTime(createdAt),
  };
}

/// `POST /reservations` / `DELETE /reservations/{id}` の応答。
class ReservationReceipt {
  const ReservationReceipt({required this.reservationId, required this.status});

  final String reservationId;

  /// 作成時 `active`、取消時 `cancelled`。
  final String status;

  factory ReservationReceipt.fromJson(Map<String, dynamic> json) =>
      ReservationReceipt(
        reservationId: json['reservationId'] as String,
        status: json['status'] as String,
      );
}
