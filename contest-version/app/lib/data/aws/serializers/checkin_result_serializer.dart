import '../../../domain/models/checkin_result.dart';
import 'checkin_record_serializer.dart';

/// CheckinResult の JSON シリアライザ
class CheckinResultSerializer {
  static CheckinResult fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String;
    switch (type) {
      case 'success':
        return CheckinSuccess(
          record: CheckinRecordSerializer.fromJson(
            json['record'] as Map<String, dynamic>,
          ),
          pointsAwarded: json['points_awarded'] as int,
          eventName: json['event_name'] as String,
        );
      case 'duplicate_error':
        return CheckinDuplicateError(
          firstCheckinAt: DateTime.parse(json['first_checkin_at'] as String),
        );
      case 'time_window_error':
        return CheckinTimeWindowError(
          eventStart: DateTime.parse(json['event_start'] as String),
          eventEnd: DateTime.parse(json['event_end'] as String),
        );
      case 'interval_error':
        return CheckinIntervalError(
          remainingSeconds: json['remaining_seconds'] as int,
        );
      case 'location_error':
        return const CheckinLocationError();
      case 'system_error':
        return CheckinSystemError(
          message: json['message'] as String,
        );
      default:
        return CheckinSystemError(message: 'Unknown result type: $type');
    }
  }

  static Map<String, dynamic> toJson(CheckinResult result) {
    return switch (result) {
      CheckinSuccess r => {
          'type': 'success',
          'record': CheckinRecordSerializer.toJson(r.record),
          'points_awarded': r.pointsAwarded,
          'event_name': r.eventName,
        },
      CheckinDuplicateError r => {
          'type': 'duplicate_error',
          'first_checkin_at': r.firstCheckinAt.toUtc().toIso8601String(),
        },
      CheckinTimeWindowError r => {
          'type': 'time_window_error',
          'event_start': r.eventStart.toUtc().toIso8601String(),
          'event_end': r.eventEnd.toUtc().toIso8601String(),
        },
      CheckinIntervalError r => {
          'type': 'interval_error',
          'remaining_seconds': r.remainingSeconds,
        },
      CheckinLocationError() => {
          'type': 'location_error',
        },
      CheckinSystemError r => {
          'type': 'system_error',
          'message': r.message,
        },
    };
  }
}
