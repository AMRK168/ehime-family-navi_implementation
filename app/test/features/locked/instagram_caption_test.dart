import 'package:ehime_navi_app/features/locked/instagram/instagram_caption.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  Event event({EventHours hours = const EventHours.unknown()}) => Event(
    eventId: 'e1',
    title: '朝市',
    source: EventSource.userSubmitted,
    startDate: DateTime(2026, 12, 5),
    endDate: DateTime(2026, 12, 13),
    startHasTime: false,
    endHasTime: false,
    hours: hours,
  );

  test('日程は日付だけ。時間があれば時間の行を足す', () {
    final caption = buildCaption(
      event(hours: const EventHours.daily([TimeSlot(open: '10:00', close: '17:00')])),
      kind: PostKind.planned,
    );
    expect(caption, contains('📅 2026年12月5日(土)〜2026年12月13日(日)'));
    expect(caption, contains('🕒 10:00〜17:00'));
  });

  test('隔週などの決まりがある掲載は、期間の代わりに決まりと次回の開催日', () {
    final e = Event(
      eventId: 'e1',
      title: 'オープンキャンパス',
      source: EventSource.userSubmitted,
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2027, 1, 31),
      startHasTime: false,
      endHasTime: false,
      recurrence: const EventRecurrence.biweekly(['sat']),
      openDates: [DateTime(2026, 12, 5), DateTime(2026, 12, 19), DateTime(2027, 1, 2)],
    );
    final caption = buildCaption(e, kind: PostKind.wish, now: DateTime(2026, 12, 8));
    expect(caption, contains('📅 隔週土曜(次回 12月19日(土))'));
    expect(caption, isNot(contains('2026年12月1日')));
    // これからの開催日が無ければ期間を出す。
    final ended = buildCaption(e, kind: PostKind.visited, now: DateTime(2027, 1, 10));
    expect(ended, contains('📅 2026年12月1日(火)〜2027年1月31日(日)'));
  });

  test('時間未定なら時間の行は無い', () {
    expect(buildCaption(event(), kind: PostKind.visited), isNot(contains('🕒')));
  });
}
