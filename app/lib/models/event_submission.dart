import '../core/util/date_codec.dart';

/// 掲載申請の本文(`eventDraft`)。api_contract 2.4。
class EventDraft {
  const EventDraft({
    required this.title,
    required this.startDate,
    required this.locationName,
    required this.description,
    this.endDate,
    this.imageKey,
  });

  final String title;
  final DateTime startDate;
  final DateTime? endDate;
  final String locationName;
  final String description;

  /// `POST /uploads/presign` で得た `imageKey`。画像なしなら null。
  final String? imageKey;

  Map<String, dynamic> toJson() => {
    'title': title,
    'startDate': toApiDateTime(startDate),
    if (endDate != null) 'endDate': toApiDateTime(endDate),
    'locationName': locationName,
    'description': description,
    if (imageKey != null) 'imageKey': imageKey,
  };
}

/// `POST /submissions` のリクエスト(リクエスト専用のドラフト)。
/// 連絡先は申請本体にのみ載せる。属性・ログとは結合しない。
class EventSubmission {
  const EventSubmission({
    required this.eventDraft,
    required this.applicantContact,
    required this.phonePublishAllowed,
  });

  final EventDraft eventDraft;

  /// 運営が連絡する電話番号(必須)。
  final String applicantContact;

  /// 承認後に電話番号を公開してよいか(必須選択)。
  final bool phonePublishAllowed;

  Map<String, dynamic> toJson() => {
    'eventDraft': eventDraft.toJson(),
    'applicantContact': applicantContact,
    'phonePublishAllowed': phonePublishAllowed,
  };
}

/// `POST /submissions` の応答。
class SubmissionReceipt {
  const SubmissionReceipt({required this.submissionId, required this.status});

  final String submissionId;

  /// 受付直後は `received`。
  final String status;

  factory SubmissionReceipt.fromJson(Map<String, dynamic> json) =>
      SubmissionReceipt(
        submissionId: json['submissionId'] as String,
        status: json['status'] as String,
      );
}

/// `POST /uploads/presign` の応答。
class PresignedUpload {
  const PresignedUpload({required this.uploadUrl, required this.imageKey});

  final String uploadUrl;
  final String imageKey;

  factory PresignedUpload.fromJson(Map<String, dynamic> json) =>
      PresignedUpload(
        uploadUrl: json['uploadUrl'] as String,
        imageKey: json['imageKey'] as String,
      );
}

/// `PUT /my-listings/{eventId}` のリクエスト。null の項目は送らない(変更なし)。
class ListingPatch {
  const ListingPatch({
    this.title,
    this.startDate,
    this.endDate,
    this.locationName,
    this.description,
  });

  final String? title;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? locationName;
  final String? description;

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title,
    if (startDate != null) 'startDate': toApiDateTime(startDate),
    if (endDate != null) 'endDate': toApiDateTime(endDate),
    if (locationName != null) 'locationName': locationName,
    if (description != null) 'description': description,
  };
}
