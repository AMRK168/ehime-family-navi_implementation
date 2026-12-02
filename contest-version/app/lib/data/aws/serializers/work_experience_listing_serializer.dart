import '../../../domain/models/work_experience_listing.dart';

/// WorkExperienceListing の JSON シリアライザ
class WorkExperienceListingSerializer {
  static WorkExperienceListing fromJson(Map<String, dynamic> json) {
    return WorkExperienceListing(
      listingId: json['listing_id'] as String,
      businessId: json['business_id'] as String,
      title: json['title'] as String,
      description: json['description'] as String,
      targetGrades: (json['target_grades'] as List<dynamic>)
          .map((e) => TargetGrade.values.byName(e as String))
          .toList(),
      maxParticipants: json['max_participants'] as int,
      availableDates: (json['available_dates'] as List<dynamic>)
          .map((e) => DateTime.parse(e as String))
          .toList(),
      listingStart: DateTime.parse(json['listing_start'] as String),
      listingEnd: DateTime.parse(json['listing_end'] as String),
      status: ListingStatus.values.byName(json['status'] as String),
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toJson(WorkExperienceListing listing) {
    return {
      'listing_id': listing.listingId,
      'business_id': listing.businessId,
      'title': listing.title,
      'description': listing.description,
      'target_grades': listing.targetGrades.map((e) => e.name).toList(),
      'max_participants': listing.maxParticipants,
      'available_dates': listing.availableDates
          .map((e) => e.toUtc().toIso8601String())
          .toList(),
      'listing_start': listing.listingStart.toUtc().toIso8601String(),
      'listing_end': listing.listingEnd.toUtc().toIso8601String(),
      'status': listing.status.name,
      'created_at': listing.createdAt?.toUtc().toIso8601String(),
    };
  }
}
