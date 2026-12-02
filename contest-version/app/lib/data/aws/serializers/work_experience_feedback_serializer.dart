import '../../../domain/models/work_experience_feedback.dart';

/// WorkExperienceFeedback の JSON シリアライザ
class WorkExperienceFeedbackSerializer {
  static WorkExperienceFeedback fromJson(Map<String, dynamic> json) {
    return WorkExperienceFeedback(
      feedbackId: json['feedback_id'] as String,
      applicationId: json['application_id'] as String,
      rating: json['rating'] as int,
      comment: json['comment'] as String?,
      submittedBy: json['submitted_by'] as String,
      submittedAt: json['submitted_at'] != null
          ? DateTime.parse(json['submitted_at'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toJson(WorkExperienceFeedback feedback) {
    return {
      'feedback_id': feedback.feedbackId,
      'application_id': feedback.applicationId,
      'rating': feedback.rating,
      'comment': feedback.comment,
      'submitted_by': feedback.submittedBy,
      'submitted_at': feedback.submittedAt?.toUtc().toIso8601String(),
    };
  }
}
