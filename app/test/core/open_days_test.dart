import 'package:ehime_navi_app/core/util/open_days.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

// backend/src/core/schedule.ts の isOpenDay / nextOpenDay と同じ規則であることを確かめる。
// 2026-12-05 は土曜、12-07 は月曜、12-08 は火曜。

const _ten = [TimeSlot(open: '10:00', close: '17:00')];

Event _event({
  DateTime? start,
  DateTime? end,
  EventHours hours = const EventHours.unknown(),
  List<DateTime> closed = const [],
}) => Event(
  eventId: 'e1',
  title: 't',
  source: EventSource.userSubmitted,
  startDate: start ?? DateTime(2026, 12, 5),
  endDate: end ?? DateTime(2026, 12, 13),
  hours: hours,
  closedDates: closed,
);

EventHours _closedOn(Set<String> days) => EventHours.weekly({
  for (final k in EventHours.weekdayKeys)
    k: days.contains(k) ? const <TimeSlot>[] : _ten,
});

void main() {
  test('weekdayKeyOf は日曜始まりのキー(weekday % 7)', () {
    expect(EventHours.weekdayKeyOf(DateTime(2026, 12, 6)), 'sun');
    expect(EventHours.weekdayKeyOf(DateTime(2026, 12, 7)), 'mon');
    expect(EventHours.weekdayKeyOf(DateTime(2026, 12, 5)), 'sat');
  });

  group('isOpenOn', () {
    test('期間内なら開催日(時間未定・毎日同じ)', () {
      for (final hours in [
        const EventHours.unknown(),
        const EventHours.daily(_ten),
      ]) {
        final e = _event(hours: hours);
        expect(isOpenOn(e, DateTime(2026, 12, 5)), isTrue);
        expect(isOpenOn(e, DateTime(2026, 12, 13, 23, 59)), isTrue);
        expect(isOpenOn(e, DateTime(2026, 12, 4)), isFalse);
        expect(isOpenOn(e, DateTime(2026, 12, 14)), isFalse);
      }
    });

    test('曜日ごとで時間帯の無い曜日は休み', () {
      final e = _event(hours: _closedOn({'mon'}));
      expect(isOpenOn(e, DateTime(2026, 12, 7)), isFalse);
      expect(isOpenOn(e, DateTime(2026, 12, 8)), isTrue);
    });

    test('お休みの日は休み', () {
      final e = _event(closed: [DateTime(2026, 12, 8)]);
      expect(isOpenOn(e, DateTime(2026, 12, 8, 12)), isFalse);
      expect(isOpenOn(e, DateTime(2026, 12, 9)), isTrue);
    });

    test('終了日なしは開始日だけ、開始日なしは開催日なし', () {
      final one = Event(
        eventId: 'e',
        title: 't',
        source: EventSource.userSubmitted,
        startDate: DateTime(2026, 12, 5),
      );
      expect(isOpenOn(one, DateTime(2026, 12, 5)), isTrue);
      expect(isOpenOn(one, DateTime(2026, 12, 6)), isFalse);
      const none = Event(eventId: 'e', title: 't', source: EventSource.aiCollected);
      expect(isOpenOn(none, DateTime(2026, 12, 5)), isFalse);
    });
  });

  group('nextOpenDay', () {
    test('from を含めて最初の開催日。期間前なら開始日から', () {
      final e = _event(hours: _closedOn({'mon'}), closed: [DateTime(2026, 12, 8)]);
      expect(nextOpenDay(e, DateTime(2026, 12, 1)), DateTime(2026, 12, 5));
      expect(nextOpenDay(e, DateTime(2026, 12, 7)), DateTime(2026, 12, 9));
    });

    test('until までに無ければ null。期間後も null', () {
      final e = _event(closed: [DateTime(2026, 12, 5), DateTime(2026, 12, 6)]);
      expect(nextOpenDay(e, DateTime(2026, 12, 5), until: DateTime(2026, 12, 6)), isNull);
      expect(nextOpenDay(e, DateTime(2026, 12, 5)), DateTime(2026, 12, 7));
      expect(nextOpenDay(e, DateTime(2026, 12, 14)), isNull);
    });

    test('全部お休みなら null', () {
      final e = _event(
        start: DateTime(2026, 12, 5),
        end: DateTime(2026, 12, 6),
        closed: [DateTime(2026, 12, 5), DateTime(2026, 12, 6)],
      );
      expect(nextOpenDay(e, DateTime(2026, 12, 1)), isNull);
    });
  });

  test('isClosedToday: 期間内で開催日でないときだけ true', () {
    final e = _event(hours: _closedOn({'mon'}));
    expect(isClosedToday(e, DateTime(2026, 12, 7, 9)), isTrue);
    expect(isClosedToday(e, DateTime(2026, 12, 8, 9)), isFalse);
    expect(isClosedToday(e, DateTime(2026, 12, 14, 9)), isFalse, reason: '期間の外');
  });

  group('開催日の一覧(openDates)がある掲載', () {
    // 隔週土曜 12/5〜1/2(12/19 はお休み)。
    final e = Event(
      eventId: 'e1',
      title: 't',
      source: EventSource.userSubmitted,
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2027, 1, 10),
      recurrence: const EventRecurrence.biweekly(['sat']),
      openDates: [DateTime(2026, 12, 5), DateTime(2026, 12, 19), DateTime(2027, 1, 2)],
      closedDates: [DateTime(2026, 12, 19)],
    );

    test('isOpenOn: 一覧にあり、お休みでない日だけ', () {
      expect(isOpenOn(e, DateTime(2026, 12, 5, 15)), isTrue);
      expect(isOpenOn(e, DateTime(2026, 12, 12)), isFalse, reason: '一覧に無い');
      expect(isOpenOn(e, DateTime(2026, 12, 19)), isFalse, reason: 'お休み');
      expect(isOpenOn(e, DateTime(2027, 1, 2)), isTrue);
    });

    test('nextOpenDay / lastOpenDay: お休みを飛ばし、until・終了日の中だけ', () {
      expect(nextOpenDay(e, DateTime(2026, 11, 1)), DateTime(2026, 12, 5));
      expect(nextOpenDay(e, DateTime(2026, 12, 6)), DateTime(2027, 1, 2));
      expect(nextOpenDay(e, DateTime(2026, 12, 6), until: DateTime(2026, 12, 31)), isNull);
      expect(nextOpenDay(e, DateTime(2027, 1, 3)), isNull);
      expect(lastOpenDay(e, DateTime(2026, 12, 1)), DateTime(2027, 1, 2));
      expect(lastOpenDay(e, DateTime(2026, 12, 1), until: DateTime(2026, 12, 31)), DateTime(2026, 12, 5));
    });

    test('一覧が空なら開催日なし', () {
      final none = Event(
        eventId: 'e2',
        title: 't',
        source: EventSource.userSubmitted,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 10),
        openDates: const [],
      );
      expect(isOpenOn(none, DateTime(2026, 12, 2)), isFalse);
      expect(nextOpenDay(none, DateTime(2026, 12, 1)), isNull);
    });

    test('isClosedToday: 決まりがある掲載は開催日でない日も「本日休み」にしない', () {
      expect(hasRecurrenceRule(e), isTrue);
      expect(isClosedToday(e, DateTime(2026, 12, 12, 9)), isFalse);
      final daily = Event(
        eventId: 'e3',
        title: 't',
        source: EventSource.userSubmitted,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 3),
        recurrence: const EventRecurrence.daily(),
        openDates: [DateTime(2026, 12, 1), DateTime(2026, 12, 3)],
      );
      expect(isClosedToday(daily, DateTime(2026, 12, 2, 9)), isTrue, reason: '期間中毎日は今までどおり');
    });
  });
}
