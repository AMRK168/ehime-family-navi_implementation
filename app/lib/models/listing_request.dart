import '../core/util/date_codec.dart';

/// 掲載への申請の種類。
/// アプリから送るのは [change] だけ。相談や質問は『運営とのやりとり』(スレッド)から送る。
abstract final class ListingRequestType {
  static const String change = 'change';

  /// 以前の相談。古いデータを読むときだけ使う。
  static const String consult = 'consult';
}

/// 変更の申請で変える項目。null の項目は送らない(入力したものだけ送る)。
class ListingChanges {
  const ListingChanges({
    this.title,
    this.locationName,
    this.description,
    this.priceBand,
    this.hoursNote,
    this.reservationRequired,
    this.websiteUrl,
    this.clearWebsite = false,
    this.startDate,
    this.endDate,
  });

  final String? title;
  final String? locationName;
  final String? description;
  final String? priceBand;
  final String? hoursNote;

  /// 事前の予約が必要か(変えるときだけ)。
  final bool? reservationRequired;

  /// 新しいホームページの URL(変えるときだけ)。
  final String? websiteUrl;

  /// true ならホームページの掲載をやめる(`websiteUrl: null` を送る。[websiteUrl] より優先)。
  final bool clearWebsite;
  final DateTime? startDate;
  final DateTime? endDate;

  bool get isEmpty => toJson().isEmpty;

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title,
    if (locationName != null) 'locationName': locationName,
    if (description != null) 'description': description,
    if (priceBand != null) 'priceBand': priceBand,
    if (hoursNote != null) 'hoursNote': hoursNote,
    if (reservationRequired != null) 'reservationRequired': reservationRequired,
    if (clearWebsite)
      'websiteUrl': null
    else if (websiteUrl != null)
      'websiteUrl': websiteUrl,
    if (startDate != null) 'startDate': formatYmd(startDate!),
    if (endDate != null) 'endDate': formatYmd(endDate!),
  };
}

/// `POST /my-listings/{eventId}/requests` のリクエスト(変更の申請)。
class ListingRequestDraft {
  /// 変更の申請。[changes] は1項目以上。[message] はひとこと(任意)。
  const ListingRequestDraft.change(this.changes, {this.message})
    : type = ListingRequestType.change;

  final String type;
  final ListingChanges changes;
  final String? message;

  Map<String, dynamic> toJson() {
    final text = message?.trim();
    return {
      'type': type,
      'changes': changes.toJson(),
      if (text != null && text.isNotEmpty) 'message': text,
    };
  }
}

/// 送った申請(`POST /my-listings/{eventId}/requests` の応答)。
class ListingRequest {
  const ListingRequest({
    required this.requestId,
    required this.eventId,
    required this.type,
    required this.status,
    this.changes,
    this.message,
    this.createdAt,
    this.resolvedAt,
    this.operatorNote,
    this.threadId,
  });

  final String requestId;
  final String eventId;

  /// [ListingRequestType]。古いデータでは `consult` もある。
  final String type;

  /// `open`(確認中)/ `applied`(反映済み)/ `rejected`(見送り)/ `answered`(回答済み)。
  final String status;
  final Map<String, dynamic>? changes;
  final String? message;
  final DateTime? createdAt;
  final DateTime? resolvedAt;

  /// 運営からのひとこと。
  final String? operatorNote;

  /// このイベントの運営とのやりとり(スレッド)。`POST /my-listings/{eventId}/requests` の応答だけに入る。
  /// スレッドが見つからない古いイベントでは null。
  final String? threadId;

  factory ListingRequest.fromJson(Map<String, dynamic> json) => ListingRequest(
    requestId: json['requestId'] as String,
    eventId: json['eventId'] as String,
    type: json['type'] as String? ?? ListingRequestType.consult,
    status: json['status'] as String? ?? 'open',
    changes: json['changes'] is Map
        ? Map<String, dynamic>.from(json['changes'] as Map)
        : null,
    message: json['message'] as String?,
    createdAt: parseDateTime(json['createdAt']),
    resolvedAt: parseDateTime(json['resolvedAt']),
    operatorNote: json['operatorNote'] as String?,
    threadId: json['threadId'] as String?,
  );
}
