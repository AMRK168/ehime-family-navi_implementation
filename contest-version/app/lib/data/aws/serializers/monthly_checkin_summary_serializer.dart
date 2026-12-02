import '../../../domain/models/monthly_checkin_summary.dart';

/// MonthlyCheckinSummary の JSON シリアライザ
class MonthlyCheckinSummarySerializer {
  static MonthlyCheckinSummary fromJson(Map<String, dynamic> json) {
    return MonthlyCheckinSummary(
      userId: json['user_id'] as String,
      year: json['year'] as int,
      month: json['month'] as int,
      checkinCount: json['checkin_count'] as int,
      totalPoints: json['total_points'] as int,
    );
  }

  static Map<String, dynamic> toJson(MonthlyCheckinSummary summary) {
    return {
      'user_id': summary.userId,
      'year': summary.year,
      'month': summary.month,
      'checkin_count': summary.checkinCount,
      'total_points': summary.totalPoints,
    };
  }
}
