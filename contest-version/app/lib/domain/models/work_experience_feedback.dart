/// 職場体験 フィードバック（体験後に学校側が記入）
class WorkExperienceFeedback {
  final String feedbackId;
  final String applicationId;
  final int rating; // 1〜5
  final String? comment;
  final String submittedBy; // 学校アカウントID
  final DateTime? submittedAt;

  const WorkExperienceFeedback({
    required this.feedbackId,
    required this.applicationId,
    required this.rating,
    this.comment,
    required this.submittedBy,
    this.submittedAt,
  });

  WorkExperienceFeedback copyWith({
    String? feedbackId,
    String? applicationId,
    int? rating,
    String? comment,
    String? submittedBy,
    DateTime? submittedAt,
  }) {
    return WorkExperienceFeedback(
      feedbackId: feedbackId ?? this.feedbackId,
      applicationId: applicationId ?? this.applicationId,
      rating: rating ?? this.rating,
      comment: comment ?? this.comment,
      submittedBy: submittedBy ?? this.submittedBy,
      submittedAt: submittedAt ?? this.submittedAt,
    );
  }
}
