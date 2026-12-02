import '../core/util/date_codec.dart';

/// `Event.source` の値。
abstract final class EventSource {
  static const String aiCollected = 'ai_collected';
  static const String userSubmitted = 'user_submitted';
}

/// イベント。api_contract 2.2 + requirements 6章1 のレスポンスと1対1。
/// `latitude` `longitude` `startDate` `endDate` `description` `locationName` `imageUrl`
/// は `completeness=partial` のとき null になりうる。
class Event {
  const Event({
    required this.eventId,
    required this.title,
    required this.source,
    this.description,
    this.locationName,
    this.latitude,
    this.longitude,
    this.startDate,
    this.endDate,
    this.startHasTime = true,
    this.endHasTime = true,
    this.category,
    this.imageUrl,
    this.sourceUrl,
    this.displayDeadline,
    this.completeness = 'full',
    this.missingFields = const [],
    this.createdAt,
    this.contactPhone,
    this.placeId,
    this.municipality,
    this.submissionStatus,
    this.recommendReasons = const [],
  });

  final String eventId;
  final String title;
  final String? description;
  final String? locationName;
  final double? latitude;
  final double? longitude;

  /// UTC。表示時に `toLocal()` する(`format/date_format.dart` が行う)。
  final DateTime? startDate;
  final DateTime? endDate;

  /// API の値が時刻を含んでいたか。AI収集のイベントは日付だけ(時刻不明)で届くため false になる。
  /// false のとき、表示は日付だけにして「時刻は不明」と案内する(0:00 と断言しない)。
  final bool startHasTime;
  final bool endHasTime;
  final String? category;
  final String? imageUrl;

  /// `ai_collected` / `user_submitted`([EventSource])。
  final String source;

  /// 出典URL。`ai_collected` では必ず入る。
  final String? sourceUrl;

  /// 予約できる最終日(日付のみ)。
  final DateTime? displayDeadline;

  /// `full` / `partial`。欠けた項目を「—」表示するためだけに使う。
  final String completeness;
  final List<String> missingFields;
  final DateTime? createdAt;

  /// `phonePublishAllowed=true` の掲載のみ入る。
  final String? contactPhone;

  /// 場所の Google place_id(座標を Google から取ったときだけ入る)。地図アプリで目的地を正確に指すのに使う。
  final String? placeId;

  /// 市町の識別子(例: `matsuyama`)。サーバーが場所や収集元から決める。分からなければ null。
  final String? municipality;

  /// `/my-listings` のみ入る(`pending` `approved` `published` など)。
  final String? submissionStatus;

  /// /events/recommend のみ入る、おすすめの理由(最大2つ。例: 「お子さまの年齢に合いそう」)。
  final List<String> recommendReasons;

  bool get isAiCollected => source == EventSource.aiCollected;
  bool get isPartial => completeness == 'partial';

  factory Event.fromJson(Map<String, dynamic> json) => Event(
    eventId: json['eventId'] as String,
    title: json['title'] as String? ?? '',
    description: json['description'] as String?,
    locationName: json['locationName'] as String?,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    startDate: parseDateTime(json['startDate']),
    endDate: parseDateTime(json['endDate']),
    startHasTime: hasTimePart(json['startDate']),
    endHasTime: hasTimePart(json['endDate']),
    category: json['category'] as String?,
    imageUrl: json['imageUrl'] as String?,
    source: json['source'] as String? ?? EventSource.userSubmitted,
    sourceUrl: json['sourceUrl'] as String?,
    displayDeadline: parseDateTime(json['displayDeadline']),
    completeness: json['completeness'] as String? ?? 'full',
    missingFields: [
      for (final f in (json['missingFields'] as List<dynamic>? ?? const []))
        f as String,
    ],
    createdAt: parseDateTime(json['createdAt']),
    contactPhone: json['contactPhone'] as String?,
    placeId: json['placeId'] as String?,
    municipality: json['municipality'] as String?,
    submissionStatus: json['submissionStatus'] as String?,
    recommendReasons: [
      for (final r in (json['recommendReasons'] as List<dynamic>? ?? const []))
        r as String,
    ],
  );

  Map<String, dynamic> toJson() => {
    'eventId': eventId,
    'title': title,
    'description': description,
    'locationName': locationName,
    'latitude': latitude,
    'longitude': longitude,
    // 時刻不明のものは日付だけで書き戻す(fromJson で同じ扱いに戻るように)。
    'startDate': startHasTime || startDate == null
        ? toApiDateTime(startDate)
        : formatYmd(startDate!),
    'endDate': endHasTime || endDate == null
        ? toApiDateTime(endDate)
        : formatYmd(endDate!),
    'category': category,
    'imageUrl': imageUrl,
    'source': source,
    'sourceUrl': sourceUrl,
    'displayDeadline': displayDeadline == null
        ? null
        : formatYmd(displayDeadline!),
    'completeness': completeness,
    'missingFields': missingFields,
    'createdAt': toApiDateTime(createdAt),
    'contactPhone': contactPhone,
    'placeId': placeId,
    'municipality': municipality,
    'submissionStatus': submissionStatus,
    if (recommendReasons.isNotEmpty) 'recommendReasons': recommendReasons,
  };
}
