import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/core/util/recurrence_dates.dart';
import 'package:ehime_navi_app/features/common/format/date_format.dart';
import 'package:ehime_navi_app/features/common/widgets/closed_today_label.dart';
import 'package:ehime_navi_app/features/common/widgets/date_badge.dart';
import 'package:ehime_navi_app/features/common/widgets/event_card.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/harness.dart';

/// 隔週(開始日の曜日)。開始日は今日の [startIn] 日後、期間は5週。
Event _biweekly(DateTime today, {int startIn = -3}) {
  final start = DateTime(today.year, today.month, today.day + startIn);
  final end = DateTime(start.year, start.month, start.day + 35);
  final r = EventRecurrence.biweekly([EventHours.weekdayKeyOf(start)]);
  return Event(
    eventId: 'e1',
    title: '隔週の催し',
    source: EventSource.userSubmitted,
    startDate: start,
    endDate: end,
    recurrence: r,
    openDates: expandOpenDates(start: start, end: end, recurrence: r),
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  Future<void> pumpBadge(WidgetTester tester, Event e, DateTime now) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                DateBadge.ofEvent(e, now: now),
                ClosedTodayLabel(event: e, now: now),
              ],
            ),
          ),
        ),
      );

  testWidgets('決まりがある掲載: 開催中でも「次回」の開催日を出し、開催日でない日も「本日休み」にしない', (tester) async {
    final now = DateTime(2026, 12, 8, 10); // 火曜
    final e = _biweekly(now); // 12/5(土)開始の隔週土曜 → 12/5・12/19・1/2
    await pumpBadge(tester, e, now);
    expect(find.text('次回\n12/19'), findsOneWidget);
    expect(find.textContaining('開催中'), findsNothing);
    expect(find.text(ClosedTodayLabel.text), findsNothing);
  });

  testWidgets('決まりがある掲載で、これからの開催日が無ければ「終了」', (tester) async {
    final now = DateTime(2027, 1, 8, 10);
    await pumpBadge(tester, _biweekly(DateTime(2026, 12, 8)), now);
    expect(find.text(DateBadge.endedText), findsOneWidget);
  });

  testWidgets('期間中毎日の掲載は今までどおり「開催中」', (tester) async {
    final now = DateTime(2026, 12, 8, 10);
    final e = Event(
      eventId: 'e2',
      title: '展示',
      source: EventSource.userSubmitted,
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 20),
      recurrence: const EventRecurrence.daily(),
      openDates: expandOpenDates(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 20)),
    );
    await pumpBadge(tester, e, now);
    expect(find.text('開催中\n〜12/20'), findsOneWidget);
  });

  testWidgets('EventCard: 隔週の掲載は日付バッジに次回の開催日', (tester) async {
    final today = DateTime.now();
    final e = _biweekly(today);
    final next = DateTime(today.year, today.month, today.day + 11);
    final h = await TestHarness.create(
      overrides: [currentUserIdProvider.overrideWithValue('u1')],
    );
    await tester.pumpWidget(
      h.app(Scaffold(body: EventCard(event: e, via: 'list'))),
    );
    expect(find.text('次回\n${formatMonthDay(next)}'), findsOneWidget);
    expect(find.text(ClosedTodayLabel.text), findsNothing);
  });
}
