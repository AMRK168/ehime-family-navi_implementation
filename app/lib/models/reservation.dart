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
    this.dayClosed = false,
    this.eventNotice,
  });

  final String reservationId;
  final String eventId;
  final String eventTitle;

  /// 予約日(日付のみ。ローカル日付の0時として扱う)。
  final DateTime reservedDate;

  /// `active` / `cancelled`。
  final String status;
  final DateTime? createdAt;

  /// 予約の後に、主催者がその日をお休みにした・掲載を取り下げたとき true。
  final bool dayClosed;

  /// イベントそのものが見られなくなった理由。`cancelled`(出典で中止・延期)/ `ended`(掲載の終了)。公開中は null。
  final String? eventNotice;

  bool get isActive => status == 'active';

  factory Reservation.fromJson(Map<String, dynamic> json) => Reservation(
    reservationId: json['reservationId'] as String,
    eventId: json['eventId'] as String,
    eventTitle: json['eventTitle'] as String? ?? '',
    reservedDate: parseDateTime(json['reservedDate']) ?? DateTime.now(),
    status: json['status'] as String? ?? 'active',
    createdAt: parseDateTime(json['createdAt']),
    dayClosed: json['dayClosed'] as bool? ?? false,
    eventNotice: json['eventNotice'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'reservationId': reservationId,
    'eventId': eventId,
    'eventTitle': eventTitle,
    'reservedDate': formatYmd(reservedDate),
    'status': status,
    'createdAt': toApiDateTime(createdAt),
    'dayClosed': dayClosed,
    'eventNotice': eventNotice,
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
