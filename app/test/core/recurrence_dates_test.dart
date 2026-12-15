import 'package:ehime_navi_app/core/util/open_days.dart';
import 'package:ehime_navi_app/core/util/recurrence_dates.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

// backend/src/core/recurrence.ts の expandOpenDates / recurrenceLabel と同じ結果になることを確かめる。
// 2026-12-01 は火曜、12-05 は土曜、2027-01-02 は土曜。

const _ten = [TimeSlot(open: '10:00', close: '17:00')];

List<DateTime> _expand(
  EventRecurrence? r, {
  DateTime? start,
  DateTime? end,
  EventHours hours = const EventHours.unknown(),
  List<DateTime> closed = const [],
}) => expandOpenDates(
  start: start ?? DateTime(2026, 12, 1),
  end: end ?? DateTime(2027, 1, 31),
  recurrence: r,
  hours: hours,
  closedDates: closed,
);

void main() {
  group('expandOpenDates', () {
    test('隔週: 火曜はじまりでも、開始日の週(月曜はじまり)から2週ごと', () {
      final dates = _expand(const EventRecurrence.biweekly(['sat']));
      expect(dates.take(4), [
        DateTime(2026, 12, 5),
        DateTime(2026, 12, 19),
        DateTime(2027, 1, 2),
        DateTime(2027, 1, 16),
      ]);
      expect(dates, hasLength(5), reason: '1/30 まで');
    });

    test('毎月 第2・第4土曜(第n は ceil(日/7))', () {
      final dates = _expand(
        const EventRecurrence.monthly(weeks: [4, 2], weekdays: ['sat']),
      );
      expect(dates, [
        DateTime(2026, 12, 12),
        DateTime(2026, 12, 26),
        DateTime(2027, 1, 9),
        DateTime(2027, 1, 23),
      ]);
    });

    test('毎週: 複数の曜日', () {
      final dates = _expand(
        const EventRecurrence.weekly(['sun', 'sat']),
        end: DateTime(2026, 12, 13),
      );
      expect(dates, [
        DateTime(2026, 12, 5),
        DateTime(2026, 12, 6),
        DateTime(2026, 12, 12),
        DateTime(2026, 12, 13),
      ]);
    });

    test('日付を選ぶ: 期間内の選んだ日だけ', () {
      final dates = _expand(
        EventRecurrence.dates([DateTime(2026, 12, 20), DateTime(2026, 12, 3)]),
      );
      expect(dates, [DateTime(2026, 12, 3), DateTime(2026, 12, 20)]);
    });

    test('曜日ごとの時間で、時間の無い曜日は除く', () {
      final hours = EventHours.weekly({
        for (final k in EventHours.weekdayKeys)
          k: k == 'mon' || k == 'tue' ? const <TimeSlot>[] : _ten,
      });
      final dates = _expand(
        null,
        end: DateTime(2026, 12, 8),
        hours: hours,
      );
      expect(dates, [
        DateTime(2026, 12, 2),
        DateTime(2026, 12, 3),
        DateTime(2026, 12, 4),
        DateTime(2026, 12, 5),
        DateTime(2026, 12, 6),
      ]);
    });

    test('お休みの日を除く。全部お休みなら空', () {
      final r = const EventRecurrence.weekly(['sat']);
      final end = DateTime(2026, 12, 13);
      expect(
        _expand(r, end: end, closed: [DateTime(2026, 12, 5)]),
        [DateTime(2026, 12, 12)],
      );
      expect(
        _expand(r, end: end, closed: [DateTime(2026, 12, 5), DateTime(2026, 12, 12)]),
        isEmpty,
      );
    });

    test('最大120日', () {
      expect(
        _expand(const EventRecurrence.daily(), end: DateTime(2027, 12, 31)),
        hasLength(kMaxOpenDates),
      );
    });
  });

  test('recurrenceLabel(曜日は月曜はじまりの順)', () {
    expect(recurrenceLabel(null), '期間中毎日');
    expect(recurrenceLabel(const EventRecurrence.daily()), '期間中毎日');
    expect(recurrenceLabel(const EventRecurrence.weekly(['sun', 'sat'])), '毎週土・日曜');
    expect(recurrenceLabel(const EventRecurrence.biweekly(['sat'])), '隔週土曜');
    expect(
      recurrenceLabel(const EventRecurrence.monthly(weeks: [4, 2], weekdays: ['sat'])),
      '毎月第2・第4土曜',
    );
    expect(
      recurrenceLabel(
        EventRecurrence.dates([DateTime(2026, 12, 3), DateTime(2026, 12, 4), DateTime(2026, 12, 5)]),
      ),
      '指定日(3日)',
    );
  });

  test('Event: recurrence・openDates・reservationRequired を読み書きする', () {
    final e = Event.fromJson({
      'eventId': 'e1',
      'title': 't',
      'source': 'user_submitted',
      'startDate': '2026-12-01',
      'endDate': '2026-12-31',
      'recurrence': {
        'type': 'monthly',
        'weeks': [2, 4],
        'weekdays': ['sat'],
      },
      'openDates': ['2026-12-12', '2026-12-26'],
      'reservationRequired': true,
    });
    expect(e.recurrence!.type, RecurrenceType.monthly);
    expect(e.openDates, [DateTime(2026, 12, 12), DateTime(2026, 12, 26)]);
    expect(e.reservationRequired, isTrue);
    final again = Event.fromJson(e.toJson());
    expect(again.toJson(), e.toJson());
    expect(e.toJson()['openDates'], ['2026-12-12', '2026-12-26']);

    final old = Event.fromJson({
      'eventId': 'e2',
      'title': 'AI',
      'source': 'ai_collected',
      'recurrence': {'type': 'unknown'},
    });
    expect(old.recurrence, isNull);
    expect(old.openDates, isNull);
    expect(old.reservationRequired, isNull);
    expect(hasRecurrenceRule(old), isFalse);
  });
}
