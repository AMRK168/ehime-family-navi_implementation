import '../../../domain/models/checkin_record.dart';
import '../../../domain/models/sponsor.dart';

/// CheckinRecord の JSON シリアライザ
class CheckinRecordSerializer {
  static CheckinRecord fromJson(Map<String, dynamic> json) {
    return CheckinRecord(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      eventId: json['event_id'] as String,
      checkinAt: DateTime.parse(json['checkin_at'] as String),
      pointsAwarded: json['points_awarded'] as int,
      sponsorRank: json['sponsor_rank'] != null
          ? SponsorRank.values.byName(json['sponsor_rank'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toJson(CheckinRecord record) {
    return {
      'id': record.id,
      'user_id': record.userId,
      'event_id': record.eventId,
      'checkin_at': record.checkinAt.toUtc().toIso8601String(),
      'points_awarded': record.pointsAwarded,
      'sponsor_rank': record.sponsorRank?.name,
    };
  }
}
