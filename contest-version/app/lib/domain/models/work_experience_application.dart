/// 職場体験 申込ステータス
enum ApplicationStatus {
  applied('申込中'),
  accepted('受諾'),
  declined('辞退'),
  completed('完了');

  final String label;
  const ApplicationStatus(this.label);
}

/// 職場体験 申込（学校側が事業者へ申し込む）
class WorkExperienceApplication {
  final String applicationId;
  final String listingId;
  final String schoolId;
  final DateTime preferredDate;
  final int numStudents;
  final String teacherName;
  final ApplicationStatus status;
  final DateTime? appliedAt;
  final DateTime? resolvedAt;

  const WorkExperienceApplication({
    required this.applicationId,
    required this.listingId,
    required this.schoolId,
    required this.preferredDate,
    required this.numStudents,
    required this.teacherName,
    this.status = ApplicationStatus.applied,
    this.appliedAt,
    this.resolvedAt,
  });

  WorkExperienceApplication copyWith({
    String? applicationId,
    String? listingId,
    String? schoolId,
    DateTime? preferredDate,
    int? numStudents,
    String? teacherName,
    ApplicationStatus? status,
    DateTime? appliedAt,
    DateTime? resolvedAt,
  }) {
    return WorkExperienceApplication(
      applicationId: applicationId ?? this.applicationId,
      listingId: listingId ?? this.listingId,
      schoolId: schoolId ?? this.schoolId,
      preferredDate: preferredDate ?? this.preferredDate,
      numStudents: numStudents ?? this.numStudents,
      teacherName: teacherName ?? this.teacherName,
      status: status ?? this.status,
      appliedAt: appliedAt ?? this.appliedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }
}
