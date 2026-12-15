import 'package:ehime_navi_app/features/locked/instagram/instagram_caption.dart';
import 'package:ehime_navi_app/models/event.dart';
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

  test('時間未定なら時間の行は無い', () {
    expect(buildCaption(event(), kind: PostKind.visited), isNot(contains('🕒')));
  });
}
