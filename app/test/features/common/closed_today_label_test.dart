import 'package:ehime_navi_app/features/common/widgets/closed_today_label.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final event = Event(
    eventId: 'e1',
    title: 't',
    source: EventSource.userSubmitted,
    startDate: DateTime(2026, 12, 5),
    endDate: DateTime(2026, 12, 13),
    closedDates: [DateTime(2026, 12, 8)],
  );

  Future<void> pump(WidgetTester tester, DateTime now) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: ClosedTodayLabel(event: event, now: now)),
    ),
  );

  testWidgets('期間内のお休みの日だけ「本日休み」', (tester) async {
    await pump(tester, DateTime(2026, 12, 8, 10));
    expect(find.text('本日休み'), findsOneWidget);

    await pump(tester, DateTime(2026, 12, 9, 10));
    expect(find.text('本日休み'), findsNothing, reason: '開催日');

    await pump(tester, DateTime(2026, 12, 20, 10));
    expect(find.text('本日休み'), findsNothing, reason: '期間の外');
  });
}
