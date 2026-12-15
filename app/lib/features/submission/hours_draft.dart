import '../../models/event_schedule.dart';
import 'submit_validators.dart';

/// 開催時間の入力途中の値(申請フォームと日程の変更で共用)。
///
/// API の [EventHours] では「曜日ごとで、まだ時間を入れていない曜日」と「休みの曜日」の区別が付かないため、
/// 入力中は休みの曜日を [weeklyClosed] で別に持つ。モードを切り替えても、それぞれの入力は残す。
class HoursDraft {
  const HoursDraft({
    this.mode = HoursMode.unknown,
    this.daily = const [],
    this.weekly = const {},
    this.weeklyClosed = const {},
  });

  final HoursMode mode;
  final List<TimeSlot> daily;

  /// 曜日キー → 時間帯。
  final Map<String, List<TimeSlot>> weekly;

  /// 休みにした曜日キー。
  final Set<String> weeklyClosed;

  factory HoursDraft.fromHours(EventHours hours) => switch (hours.mode) {
    HoursMode.unknown => const HoursDraft(),
    HoursMode.daily => HoursDraft(mode: HoursMode.daily, daily: hours.slots),
    HoursMode.weekly => HoursDraft(
      mode: HoursMode.weekly,
      weekly: {
        for (final key in EventHours.weekdayKeys)
          key: hours.days[key] ?? const [],
      },
      weeklyClosed: {
        for (final key in EventHours.weekdayKeys)
          if ((hours.days[key] ?? const []).isEmpty) key,
      },
    ),
  };

  List<TimeSlot> slotsOf(String day) => weekly[day] ?? const [];

  bool isClosed(String day) => weeklyClosed.contains(day);

  /// モードを切り替える。初めて「曜日ごと」にしたときは、「毎日同じ」の時間を各曜日に入れておく。
  HoursDraft withMode(HoursMode next) {
    final copyDaily = next == HoursMode.weekly &&
        weekly.values.every((s) => s.isEmpty) &&
        daily.isNotEmpty;
    return HoursDraft(
      mode: next,
      daily: daily,
      weekly: copyDaily
          ? {for (final key in EventHours.weekdayKeys) key: daily}
          : weekly,
      weeklyClosed: weeklyClosed,
    );
  }

  HoursDraft withDaily(List<TimeSlot> slots) => HoursDraft(
    mode: mode,
    daily: slots,
    weekly: weekly,
    weeklyClosed: weeklyClosed,
  );

  HoursDraft withDay(String day, List<TimeSlot> slots) => HoursDraft(
    mode: mode,
    daily: daily,
    weekly: {...weekly, day: slots},
    weeklyClosed: weeklyClosed,
  );

  HoursDraft withClosed(String day, bool closed) => HoursDraft(
    mode: mode,
    daily: daily,
    weekly: weekly,
    weeklyClosed: closed ? {...weeklyClosed, day} : ({...weeklyClosed}..remove(day)),
  );

  /// 入力の検証。問題が無ければ null。
  String? validate() {
    switch (mode) {
      case HoursMode.unknown:
        return null;
      case HoursMode.daily:
        if (daily.isEmpty) return '時間を追加するか、「未定」を選んでください';
        return validateSlots(daily);
      case HoursMode.weekly:
        var openDays = 0;
        for (final key in EventHours.displayOrder) {
          if (isClosed(key)) continue;
          final label = EventHours.weekdayLabels[key];
          final slots = slotsOf(key);
          if (slots.isEmpty) return '$label曜日の時間を追加するか、休みにしてください';
          final error = validateSlots(slots);
          if (error != null) return '$label曜日: $error';
          openDays++;
        }
        if (openDays == 0) return '開催する曜日を1つ以上選んでください';
        return null;
    }
  }

  /// API に送る形。[validate] が null のときに使う。
  EventHours toHours() => switch (mode) {
    HoursMode.unknown => const EventHours.unknown(),
    HoursMode.daily => EventHours.daily(_sorted(daily)),
    HoursMode.weekly => EventHours.weekly({
      for (final key in EventHours.weekdayKeys)
        key: isClosed(key) ? const [] : _sorted(slotsOf(key)),
    }),
  };

  static List<TimeSlot> _sorted(List<TimeSlot> slots) =>
      [...slots]..sort((a, b) => a.openMinutes.compareTo(b.openMinutes));
}
