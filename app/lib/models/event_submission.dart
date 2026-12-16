import '../core/util/date_codec.dart';
import 'event_recurrence.dart';
import 'event_schedule.dart';

/// 掲載申請の本文(`eventDraft`)。api_contract 2.4 / business_listing_spec_v2.md 3章。
/// 日付は `YYYY-MM-DD` だけで送る(時刻つきはサーバーが 400 にする)。時刻は [hours] で持つ。
class EventDraft {
  const EventDraft({
    required this.title,
    required this.startDate,
    required this.locationName,
    required this.description,
    required this.priceBand,
    required this.reservationRequired,
    this.endDate,
    this.imageKey,
    this.hours = const EventHours.unknown(),
    this.closedDates = const [],
    this.hoursNote,
    this.recurrence = const EventRecurrence.daily(),
    this.websiteUrl,
  });

  final String title;

  /// 開始日(年月日だけを使う)。
  final DateTime startDate;

  /// 終了日。1日だけの催しは null(サーバーが開始日と同じにする)。
  final DateTime? endDate;
  final String locationName;
  final String description;

  /// `POST /uploads/presign` で得た `imageKey`。画像なしなら null。
  final String? imageKey;

  /// 料金帯(`PriceBand.submittable` のどれか。`unknown` は不可)。
  final String priceBand;
  final EventHours hours;

  /// 期間内のお休みの日。
  final List<DateTime> closedDates;

  /// 時間の補足(60字以内)。空なら送らない。
  final String? hoursNote;

  /// 開催日の決め方(既定は期間中毎日)。
  final EventRecurrence recurrence;

  /// 事前の予約が必要か(必須)。
  final bool reservationRequired;

  /// ホームページの URL(任意。http/https・500字以内)。空なら送らない。
  final String? websiteUrl;

  /// 画像のアップロード後に imageKey だけ差し替える。
  EventDraft withImageKey(String? key) => EventDraft(
    title: title,
    startDate: startDate,
    endDate: endDate,
    locationName: locationName,
    description: description,
    priceBand: priceBand,
    reservationRequired: reservationRequired,
    imageKey: key,
    hours: hours,
    closedDates: closedDates,
    hoursNote: hoursNote,
    recurrence: recurrence,
    websiteUrl: websiteUrl,
  );

  Map<String, dynamic> toJson() {
    final note = hoursNote?.trim();
    final website = websiteUrl?.trim();
    return {
      'title': title,
      'startDate': formatYmd(startDate),
      if (endDate != null) 'endDate': formatYmd(endDate!),
      'locationName': locationName,
      'description': description,
      if (imageKey != null) 'imageKey': imageKey,
      'priceBand': priceBand,
      'hours': hours.toJson(),
      'closedDates': [for (final d in closedDates) formatYmd(d)],
      if (note != null && note.isNotEmpty) 'hoursNote': note,
      'recurrence': recurrence.toJson(),
      'reservationRequired': reservationRequired,
      if (website != null && website.isNotEmpty) 'websiteUrl': website,
    };
  }
}

/// `POST /submissions` のリクエスト(リクエスト専用のドラフト)。
/// 連絡先は申請本体にのみ載せる。属性・ログとは結合しない。
class EventSubmission {
  const EventSubmission({
    required this.eventDraft,
    required this.applicantContact,
    required this.phonePublishAllowed,
    this.previousEventId,
  });

  final EventDraft eventDraft;

  /// 運営が連絡する電話番号(必須)。
  final String applicantContact;

  /// 承認後に電話番号を公開してよいか(必須選択)。
  final bool phonePublishAllowed;

  /// 再申請のとき、元のイベントの ID(掲載管理の「再申請」から)。
  final String? previousEventId;

  Map<String, dynamic> toJson() => {
    'eventDraft': eventDraft.toJson(),
    'applicantContact': applicantContact,
    'phonePublishAllowed': phonePublishAllowed,
    if (previousEventId != null) 'previousEventId': previousEventId,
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

/// `PUT /my-listings/{eventId}/schedule` のリクエスト。null の項目は送らない(変更なし)。
/// 開催期間は縮めることだけできる(延ばす・移すのは「変更の申請」)。
class SchedulePatch {
  const SchedulePatch({
    this.startDate,
    this.endDate,
    this.hours,
    this.closedDates,
    this.recurrence,
  });

  final DateTime? startDate;
  final DateTime? endDate;
  final EventHours? hours;
  final List<DateTime>? closedDates;

  /// 開催日の決め方(変えたときだけ)。
  final EventRecurrence? recurrence;

  bool get isEmpty =>
      startDate == null &&
      endDate == null &&
      hours == null &&
      closedDates == null &&
      recurrence == null;

  Map<String, dynamic> toJson() => {
    if (startDate != null) 'startDate': formatYmd(startDate!),
    if (endDate != null) 'endDate': formatYmd(endDate!),
    if (hours != null) 'hours': hours!.toJson(),
    if (closedDates != null)
      'closedDates': [for (final d in closedDates!) formatYmd(d)],
    if (recurrence != null) 'recurrence': recurrence!.toJson(),
  };
}
