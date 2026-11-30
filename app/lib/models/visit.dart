import '../core/util/date_codec.dart';

/// 来訪記録(「行ってきた」。本人のみ・非公開。api_contract 2.3b)。
class Visit {
  const Visit({required this.visitId, required this.eventId, this.visitedAt});

  final String visitId;
  final String eventId;

  /// `GET /visits` のみ入る。`POST /visits` の応答では null。
  final DateTime? visitedAt;

  factory Visit.fromJson(Map<String, dynamic> json) => Visit(
    visitId: json['visitId'] as String,
    eventId: json['eventId'] as String,
    visitedAt: parseDateTime(json['visitedAt']),
  );

  Map<String, dynamic> toJson() => {
    'visitId': visitId,
    'eventId': eventId,
    'visitedAt': toApiDateTime(visitedAt),
  };
}
