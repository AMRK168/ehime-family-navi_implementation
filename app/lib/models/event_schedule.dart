// 開催時間(business_listing_spec_v2.md 3.1。backend/src/core/schedule.ts と同じ形)。

/// 1つの時間帯(`HH:MM`〜`HH:MM`。日をまたがない)。
class TimeSlot {
  const TimeSlot({required this.open, required this.close});

  /// `HH:MM`(24時間表記・ゼロ埋め)。
  final String open;
  final String close;

  /// 0:00 からの分。不正な値は 0。
  static int minutesOf(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  /// 分 → `HH:MM`。
  static String hhmmOf(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  int get openMinutes => minutesOf(open);
  int get closeMinutes => minutesOf(close);

  factory TimeSlot.fromJson(Map<String, dynamic> json) => TimeSlot(
    open: json['open'] as String,
    close: json['close'] as String,
  );

  Map<String, dynamic> toJson() => {'open': open, 'close': close};

  @override
  bool operator ==(Object other) =>
      other is TimeSlot && other.open == open && other.close == close;

  @override
  int get hashCode => Object.hash(open, close);

  @override
  String toString() => '$open-$close';
}

/// `hours.mode`。
enum HoursMode { unknown, daily, weekly }

/// 開催時間。`unknown`(未定・不明。AI収集は常にこれ)/ `daily`(毎日同じ)/ `weekly`(曜日ごと。空の曜日は定休日)。
class EventHours {
  const EventHours.unknown()
    : mode = HoursMode.unknown,
      slots = const [],
      days = const {};

  const EventHours.daily(this.slots)
    : mode = HoursMode.daily,
      days = const {};

  /// [days] は [weekdayKeys] の7曜日すべてを持つ(無い曜日は休み扱い)。
  const EventHours.weekly(this.days)
    : mode = HoursMode.weekly,
      slots = const [];

  final HoursMode mode;

  /// `daily` の時間帯。
  final List<TimeSlot> slots;

  /// `weekly` の曜日ごとの時間帯(キーは [weekdayKeys])。
  final Map<String, List<TimeSlot>> days;

  /// 曜日のキー。`DateTime.weekday % 7` の順(日曜始まり)。
  static const List<String> weekdayKeys = [
    'sun',
    'mon',
    'tue',
    'wed',
    'thu',
    'fri',
    'sat',
  ];

  /// 表示の順(月曜始まり)。
  static const List<String> displayOrder = [
    'mon',
    'tue',
    'wed',
    'thu',
    'fri',
    'sat',
    'sun',
  ];

  static const Map<String, String> weekdayLabels = {
    'sun': '日',
    'mon': '月',
    'tue': '火',
    'wed': '水',
    'thu': '木',
    'fri': '金',
    'sat': '土',
  };

  /// 日付の曜日キー(`sun`〜`sat`)。
  static String weekdayKeyOf(DateTime date) =>
      weekdayKeys[date.weekday % 7];

  bool get isUnknown => mode == HoursMode.unknown;

  /// その日の時間帯。時間未定(unknown)は null。`weekly` で空の配列はその曜日が休み。
  List<TimeSlot>? slotsOn(DateTime date) => switch (mode) {
    HoursMode.unknown => null,
    HoursMode.daily => slots,
    HoursMode.weekly => days[weekdayKeyOf(date)] ?? const [],
  };

  /// 不正・未指定の値は unknown にする(表示を壊さないため)。
  factory EventHours.fromJson(Object? json) {
    if (json is! Map) return const EventHours.unknown();
    List<TimeSlot> parse(Object? v) => [
      for (final s in (v is List ? v : const []))
        if (s is Map) TimeSlot.fromJson(Map<String, dynamic>.from(s)),
    ];
    switch (json['mode']) {
      case 'daily':
        return EventHours.daily(parse(json['slots']));
      case 'weekly':
        final raw = json['days'];
        final map = raw is Map ? raw : const {};
        return EventHours.weekly({
          for (final key in weekdayKeys) key: parse(map[key]),
        });
      default:
        return const EventHours.unknown();
    }
  }

  Map<String, dynamic> toJson() => switch (mode) {
    HoursMode.unknown => {'mode': 'unknown'},
    HoursMode.daily => {
      'mode': 'daily',
      'slots': [for (final s in slots) s.toJson()],
    },
    HoursMode.weekly => {
      'mode': 'weekly',
      'days': {
        for (final key in weekdayKeys)
          key: [for (final s in days[key] ?? const <TimeSlot>[]) s.toJson()],
      },
    },
  };

  @override
  bool operator ==(Object other) =>
      other is EventHours && other.toJson().toString() == toJson().toString();

  @override
  int get hashCode => toJson().toString().hashCode;
}
