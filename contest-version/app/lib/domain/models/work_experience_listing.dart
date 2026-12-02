/// 対象学年
enum TargetGrade {
  elementary('小学生'),
  juniorHigh('中学生'),
  highSchool('高校生'),
  university('大学生');

  final String label;
  const TargetGrade(this.label);
}

/// 職場体験掲載ステータス
enum ListingStatus {
  pending('審査中'),
  approved('承認済み'),
  rejected('却下'),
  expired('期限切れ');

  final String label;
  const ListingStatus(this.label);
}

/// 職場体験掲載（地域事業者が登録する体験情報）
class WorkExperienceListing {
  final String listingId;
  final String businessId;
  final String title;
  final String description;
  final List<TargetGrade> targetGrades;
  final int maxParticipants;
  final List<DateTime> availableDates;
  final DateTime listingStart;
  final DateTime listingEnd;
  final ListingStatus status;
  final DateTime? createdAt;

  const WorkExperienceListing({
    required this.listingId,
    required this.businessId,
    required this.title,
    required this.description,
    required this.targetGrades,
    required this.maxParticipants,
    required this.availableDates,
    required this.listingStart,
    required this.listingEnd,
    this.status = ListingStatus.pending,
    this.createdAt,
  });

  WorkExperienceListing copyWith({
    String? listingId,
    String? businessId,
    String? title,
    String? description,
    List<TargetGrade>? targetGrades,
    int? maxParticipants,
    List<DateTime>? availableDates,
    DateTime? listingStart,
    DateTime? listingEnd,
    ListingStatus? status,
    DateTime? createdAt,
  }) {
    return WorkExperienceListing(
      listingId: listingId ?? this.listingId,
      businessId: businessId ?? this.businessId,
      title: title ?? this.title,
      description: description ?? this.description,
      targetGrades: targetGrades ?? this.targetGrades,
      maxParticipants: maxParticipants ?? this.maxParticipants,
      availableDates: availableDates ?? this.availableDates,
      listingStart: listingStart ?? this.listingStart,
      listingEnd: listingEnd ?? this.listingEnd,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
