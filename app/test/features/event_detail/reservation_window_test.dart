import 'package:ehime_navi_app/features/event_detail/reservation_window.dart';
import 'package:ehime_navi_app/models/event.dart';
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

  test('開催日が未定なら予約できない', () {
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

  test('終了済みは予約できない', () {
    final w = ReservationWindow.of(
      _event(start: DateTime(2026, 10, 1), end: DateTime(2026, 10, 5)),
      now,
    );
    expect(w.isAvailable, isFalse);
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
