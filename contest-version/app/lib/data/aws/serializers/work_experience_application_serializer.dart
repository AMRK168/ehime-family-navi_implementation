import '../../../domain/models/work_experience_application.dart';

/// WorkExperienceApplication の JSON シリアライザ
class WorkExperienceApplicationSerializer {
  static WorkExperienceApplication fromJson(Map<String, dynamic> json) {
    return WorkExperienceApplication(
      applicationId: json['application_id'] as String,
      listingId: json['listing_id'] as String,
      schoolId: json['school_id'] as String,
      preferredDate: DateTime.parse(json['preferred_date'] as String),
      numStudents: json['num_students'] as int,
      teacherName: json['teacher_name'] as String,
      status: ApplicationStatus.values.byName(json['status'] as String),
      appliedAt: json['applied_at'] != null
          ? DateTime.parse(json['applied_at'] as String)
          : null,
      resolvedAt: json['resolved_at'] != null
          ? DateTime.parse(json['resolved_at'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toJson(WorkExperienceApplication application) {
    return {
      'application_id': application.applicationId,
      'listing_id': application.listingId,
      'school_id': application.schoolId,
      'preferred_date': application.preferredDate.toUtc().toIso8601String(),
      'num_students': application.numStudents,
      'teacher_name': application.teacherName,
      'status': application.status.name,
      'applied_at': application.appliedAt?.toUtc().toIso8601String(),
      'resolved_at': application.resolvedAt?.toUtc().toIso8601String(),
    };
  }
}
