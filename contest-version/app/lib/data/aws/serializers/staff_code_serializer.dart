import '../../../domain/models/staff_code.dart';

/// StaffCode の JSON シリアライザ
class StaffCodeSerializer {
  static StaffCode fromJson(Map<String, dynamic> json) {
    return StaffCode(
      code: json['code'] as String,
      eventId: json['event_id'] as String,
      eventTitle: json['event_title'] as String,
      role: StaffRole.values.byName(json['role'] as String),
    );
  }

  static Map<String, dynamic> toJson(StaffCode staffCode) {
    return {
      'code': staffCode.code,
      'event_id': staffCode.eventId,
      'event_title': staffCode.eventTitle,
      'role': staffCode.role.name,
    };
  }
}
