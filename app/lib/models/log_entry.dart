import '../core/util/date_codec.dart';

/// 行動ログ1件(`POST /logs` の `events[]`。api_contract 2.6)。
/// `userId` はサーバーがトークンから付与するため持たない。
class LogEntry {
  const LogEntry({
    required this.eventType,
    required this.payload,
    required this.clientTime,
  });

  final String eventType;

  /// 許可キーのみ(`core/analytics/analytics_events.dart` の [AnalyticsKeys])。
  final Map<String, Object?> payload;

  /// 端末時刻(UTC)。
  final DateTime clientTime;

  factory LogEntry.fromJson(Map<String, dynamic> json) => LogEntry(
    eventType: json['eventType'] as String,
    payload: Map<String, Object?>.from(json['payload'] as Map? ?? const {}),
    clientTime: parseDateTime(json['clientTime']) ?? DateTime.now().toUtc(),
  );

  Map<String, dynamic> toJson() => {
    'eventType': eventType,
    'payload': payload,
    'clientTime': toApiDateTime(clientTime),
  };
}
