import 'package:ehime_navi_app/features/event_detail/reservation_window.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

Event _event({DateTime? start, DateTime? end, DateTime? deadline}) => Event(
  eventId: 'e1',
  title: 't',
  source: EventSource.userSubmitted,
  startDate: start,
  endDate: end,
  displayDeadline: deadline,
);

void main() {
  final now = DateTime(2026, 11, 10, 15, 30);

  test('開催日が未定なら予定に入れられない', () {
    final w = ReservationWindow.of(_event(), now);
    expect(w.isAvailable, isFalse);
    expect(w.unavailableReason, isNotNull);
  });

  test('開催期間内で今日以降: 今日から終了日まで', () {
    final w = ReservationWindow.of(
      _event(start: DateTime(2026, 11, 1, 9), end: DateTime(2026, 11, 20, 17)),
      now,
    );
    expect(w.isAvailable, isTrue);
    expect(w.first, DateTime(2026, 11, 10));
    expect(w.last, DateTime(2026, 11, 20));
  });

  test('開催前: 開始日から', () {
    final w = ReservationWindow.of(
      _event(start: DateTime(2026, 12, 1, 9), end: DateTime(2026, 12, 3, 17)),
      now,
    );
    expect(w.first, DateTime(2026, 12, 1));
    expect(w.last, DateTime(2026, 12, 3));
  });

  test('終了日なしは開始日の1日だけ', () {
    final w = ReservationWindow.of(
      _event(start: DateTime(2026, 12, 1, 9)),
      now,
    );
    expect(w.first, DateTime(2026, 12, 1));
    expect(w.last, DateTime(2026, 12, 1));
  });

  test('掲載期限が終了日より前なら期限まで', () {
    final w = ReservationWindow.of(
      _event(
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 30),
        deadline: DateTime(2026, 11, 15),
      ),
      now,
    );
    expect(w.last, DateTime(2026, 11, 15));
  });

  test('掲載期限が今日より前なら受付期限切れ', () {
    final w = ReservationWindow.of(
      _event(
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 30),
        deadline: DateTime(2026, 11, 5),
      ),
      now,
    );
    expect(w.isAvailable, isFalse);
  });

  test('終了済みは予定に入れられない', () {
    final w = ReservationWindow.of(
      _event(start: DateTime(2026, 10, 1), end: DateTime(2026, 10, 5)),
      now,
    );
    expect(w.isAvailable, isFalse);
  });

  group('開催日だけ選べる', () {
    // 2026-11-10 は火曜。
    Event scheduled({EventHours? hours, List<DateTime> closed = const []}) =>
        Event(
          eventId: 'e1',
          title: 't',
          source: EventSource.userSubmitted,
          startDate: DateTime(2026, 11, 9),
          endDate: DateTime(2026, 11, 22),
          hours: hours ?? const EventHours.unknown(),
          closedDates: closed,
        );

    const ten = [TimeSlot(open: '10:00', close: '17:00')];
    EventHours weekly({required Set<String> closedDays}) => EventHours.weekly({
      for (final k in EventHours.weekdayKeys)
        k: closedDays.contains(k) ? const <TimeSlot>[] : ten,
    });

    test('今日がお休みなら、最初の開催日から始まる', () {
      final w = ReservationWindow.of(
        scheduled(closed: [DateTime(2026, 11, 10), DateTime(2026, 11, 11)]),
        now,
      );
      expect(w.isAvailable, isTrue);
      expect(w.first, DateTime(2026, 11, 12));
      expect(w.last, DateTime(2026, 11, 22));
      expect(w.isSelectable(DateTime(2026, 11, 11)), isFalse, reason: 'お休みの日');
      expect(w.isSelectable(DateTime(2026, 11, 12)), isTrue);
      expect(w.isSelectable(DateTime(2026, 11, 23)), isFalse, reason: '期間の外');
    });

    test('曜日ごとの定休日は選べない', () {
      final w = ReservationWindow.of(
        scheduled(hours: weekly(closedDays: {'tue', 'wed'})),
        now,
      );
      expect(w.first, DateTime(2026, 11, 12), reason: '火・水が定休日なので木曜から');
      expect(w.isSelectable(DateTime(2026, 11, 17)), isFalse, reason: '火曜');
      expect(w.isSelectable(DateTime(2026, 11, 16)), isTrue, reason: '月曜');
    });

    test('予定に入れられる開催日が無ければ入れられない', () {
      final w = ReservationWindow.of(
        Event(
          eventId: 'e1',
          title: 't',
          source: EventSource.userSubmitted,
          startDate: DateTime(2026, 11, 10),
          endDate: DateTime(2026, 11, 11),
          closedDates: [DateTime(2026, 11, 10), DateTime(2026, 11, 11)],
        ),
        now,
      );
      expect(w.isAvailable, isFalse);
      expect(w.unavailableReason, '予定に入れられる開催日がありません');
      expect(w.isSelectable(DateTime(2026, 11, 10)), isFalse);
    });
  });

  test('開催日の一覧がある掲載: 最初の開催日から最後の開催日まで、一覧の日だけ選べる', () {
    // 隔週土曜。2026-11-14・11-28・12-12 が開催日(11-10 は火曜)。
    final w = ReservationWindow.of(
      Event(
        eventId: 'e1',
        title: 't',
        source: EventSource.userSubmitted,
        startDate: DateTime(2026, 11, 3),
        endDate: DateTime(2026, 12, 20),
        recurrence: const EventRecurrence.biweekly(['sat']),
        openDates: [
          DateTime(2026, 11, 7),
          DateTime(2026, 11, 14),
          DateTime(2026, 11, 28),
          DateTime(2026, 12, 12),
        ],
      ),
      now,
    );
    expect(w.isAvailable, isTrue);
    expect(w.first, DateTime(2026, 11, 14), reason: '11/7 は過ぎている');
    expect(w.last, DateTime(2026, 12, 12), reason: '終了日 12/20 ではなく最後の開催日');
    expect(w.isSelectable(DateTime(2026, 11, 14)), isTrue);
    expect(w.isSelectable(DateTime(2026, 11, 21)), isFalse, reason: '開催しない週の土曜');
    expect(w.isSelectable(DateTime(2026, 11, 15)), isFalse, reason: '開催日でない');
    expect(w.isSelectable(DateTime(2026, 11, 28)), isTrue);
  });

  test('開催日の一覧が今日より前だけなら予定に入れられない', () {
    final w = ReservationWindow.of(
      Event(
        eventId: 'e1',
        title: 't',
        source: EventSource.userSubmitted,
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30),
        recurrence: EventRecurrence.dates([DateTime(2026, 11, 3)]),
        openDates: [DateTime(2026, 11, 3)],
      ),
      now,
    );
    expect(w.isAvailable, isFalse);
    expect(w.unavailableReason, '予定に入れられる開催日がありません');
  });

  test('当日開催の最終日は今日だけ選べる', () {
    final w = ReservationWindow.of(
      _event(start: DateTime(2026, 11, 10, 9), end: DateTime(2026, 11, 10, 17)),
      now,
    );
    expect(w.first, DateTime(2026, 11, 10));
    expect(w.last, DateTime(2026, 11, 10));
  });
}
