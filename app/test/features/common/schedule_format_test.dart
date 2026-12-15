import 'package:ehime_navi_app/features/common/format/schedule_format.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _base = [TimeSlot(open: '10:00', close: '17:00')];
const _weekend = [TimeSlot(open: '09:00', close: '18:00')];

EventHours _weekly(Map<String, List<TimeSlot>> overrides) => EventHours.weekly({
  for (final k in EventHours.weekdayKeys) k: overrides[k] ?? _base,
});

Event _event({
  EventHours hours = const EventHours.unknown(),
  List<DateTime> closed = const [],
}) => Event(
  eventId: 'e1',
  title: 't',
  source: EventSource.userSubmitted,
  startDate: DateTime(2026, 12, 5),
  endDate: DateTime(2026, 12, 13),
  hours: hours,
  closedDates: closed,
);

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  group('hoursText', () {
    test('時間未定は null', () {
      expect(hoursText(const EventHours.unknown()), isNull);
    });

    test('毎日同じ: 時間帯を「、」でつなぐ', () {
      expect(
        hoursText(
          const EventHours.daily([
            TimeSlot(open: '10:00', close: '12:00'),
            TimeSlot(open: '13:00', close: '16:00'),
          ]),
        ),
        '10:00〜12:00、13:00〜16:00',
      );
    });

    test('曜日ごと: いちばん多い時間を基本にし、違う曜日を括弧で添える(時の先頭の0は落とす)', () {
      expect(
        hoursText(_weekly({'sat': _weekend, 'sun': _weekend})),
        '10:00〜17:00(土・日は 9:00〜18:00)',
      );
    });

    test('曜日ごと: 全部同じなら括弧なし。休みの曜日は時間に出さない', () {
      expect(hoursText(_weekly({'mon': const []})), '10:00〜17:00');
    });

    test('曜日ごと: 例外が2種類', () {
      expect(
        hoursText(
          _weekly({
            'sat': _weekend,
            'sun': const [TimeSlot(open: '09:00', close: '12:00')],
          }),
        ),
        '10:00〜17:00(土は 9:00〜18:00、日は 9:00〜12:00)',
      );
    });
  });

  group('closedText', () {
    final now = DateTime(2026, 12, 5, 9);

    test('定休日と、今日以降で期間内のお休みの日', () {
      expect(
        closedText(
          _event(
            hours: _weekly({'mon': const []}),
            closed: [DateTime(2026, 12, 8)],
          ),
          now: now,
        ),
        '毎週月曜、12月8日(火)',
      );
    });

    test('定休日が複数', () {
      expect(
        closedText(_event(hours: _weekly({'mon': const [], 'tue': const []})), now: now),
        '毎週月・火曜',
      );
    });

    test('過ぎた日・期間の外の日は出さない。何も無ければ null', () {
      expect(
        closedText(
          _event(closed: [DateTime(2026, 12, 4), DateTime(2026, 12, 20)]),
          now: now,
        ),
        isNull,
      );
      expect(closedText(_event(), now: now), isNull);
      expect(
        closedText(
          _event(closed: [DateTime(2026, 12, 9), DateTime(2026, 12, 6)]),
          now: now,
        ),
        '12月6日(日)、12月9日(水)',
        reason: '日付順',
      );
    });
  });
}
