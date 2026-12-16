import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/features/submission/my_listings_screen.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:ehime_navi_app/models/thread.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'harness.dart';

// 掲載管理(MyListingsScreen)のテストで共用する準備。

/// 今日から n 日後(ローカル日付)。
DateTime inDays(int n) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + n);
}

/// 掲載中の掲載(3日後〜10日後・毎日 10:00〜17:00)。
Event listingEvent(
  String id,
  String title, {
  int expiresIn = 60,
  String status = 'published',
  bool expired = false,
  EventRecurrence? recurrence,
  List<DateTime>? openDates,
}) => Event(
  eventId: id,
  title: title,
  source: EventSource.userSubmitted,
  locationName: '松山城',
  description: '説明',
  startDate: inDays(3),
  endDate: inDays(10),
  hours: const EventHours.daily([TimeSlot(open: '10:00', close: '17:00')]),
  submissionStatus: status,
  expiresAt: inDays(expiresIn),
  expired: expired,
  recurrence: recurrence,
  openDates: openDates,
);

/// 掲載中のイベント [eventId] の運営とのやりとり。[lastOperator] は運営の最後の発言の日時。
ThreadSummary listingThread(
  String id,
  String eventId, {
  DateTime? lastOperator,
}) => ThreadSummary(
  threadId: id,
  title: '朝市まつり',
  submissionStatus: ThreadSubmissionStatus.published,
  eventId: eventId,
  createdAt: DateTime.utc(2026, 12, 1),
  lastMessageAt: lastOperator ?? DateTime.utc(2026, 12, 1),
  lastOperatorMessageAt: lastOperator ?? DateTime.utc(2026, 12, 1),
);

/// 掲載管理を開く。
Future<TestHarness> openMyListings(
  WidgetTester tester,
  FakeBusinessRepository repo, {
  FakeThreadRepository? threads,
}) async {
  useTallScreen(tester);
  final h = await TestHarness.create(
    overrides: [
      businessRepositoryProvider.overrideWithValue(repo),
      threadRepositoryProvider.overrideWithValue(
        threads ?? FakeThreadRepository(),
      ),
      currentUserIdProvider.overrideWithValue('u1'),
    ],
  );
  await tester.pumpWidget(h.app(const MyListingsScreen()));
  await tester.pumpAndSettle();
  return h;
}
