import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/app/tab_icon.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/features/thread/threads_refresher.dart';
import 'package:ehime_navi_app/models/thread.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/support/fakes.dart';
import '../features/support/harness.dart';

ThreadSummary _thread(String id, {String? eventId, bool unread = true}) =>
    ThreadSummary(
      threadId: id,
      title: 'イベント',
      submissionStatus: ThreadSubmissionStatus.published,
      eventId: eventId,
      createdAt: DateTime.utc(2026, 12, 1),
      lastMessageAt: DateTime.utc(2026, 12, 2),
      lastOperatorMessageAt: unread
          ? DateTime.utc(2026, 12, 2)
          : DateTime.utc(2026, 12, 1),
    );

Future<(TestHarness, FakeThreadRepository)> _pump(
  WidgetTester tester,
  List<ThreadSummary> threads,
) async {
  final repo = FakeThreadRepository(threads: threads);
  final h = await TestHarness.create(
    overrides: [
      threadRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue('u1'),
    ],
  );
  await tester.pumpWidget(
    h.app(
      ThreadsRefresher(
        child: Row(
          children: [
            for (final tab in MainTab.values)
              TabIcon(key: ValueKey(tab), tab: tab),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (h, repo);
}

bool _dotOn(WidgetTester tester, MainTab tab) => tester
    .widget<Badge>(
      find.descendant(
        of: find.byKey(ValueKey(tab)),
        matching: find.byType(Badge),
      ),
    )
    .isLabelVisible;

void main() {
  testWidgets('未読があれば「イベント掲載」に赤い点。掲載のスレッドなら「掲載管理」にも', (tester) async {
    await _pump(tester, [_thread('t1', eventId: 'e1')]);
    expect(_dotOn(tester, MainTab.submit), isTrue);
    expect(_dotOn(tester, MainTab.listings), isTrue);
    expect(_dotOn(tester, MainTab.home), isFalse);
  });

  testWidgets('承認前のスレッドの未読は「イベント掲載」だけ', (tester) async {
    await _pump(tester, [_thread('t1')]);
    expect(_dotOn(tester, MainTab.submit), isTrue);
    expect(_dotOn(tester, MainTab.listings), isFalse);
  });

  testWidgets('未読が無ければ点を出さない', (tester) async {
    await _pump(tester, [_thread('t1', eventId: 'e1', unread: false)]);
    expect(_dotOn(tester, MainTab.submit), isFalse);
    expect(_dotOn(tester, MainTab.listings), isFalse);
  });

  testWidgets('「イベント掲載」「掲載管理」に切り替えたときと、アプリに戻ったときに取り直す', (tester) async {
    final (h, repo) = await _pump(tester, const []);
    expect(repo.listCalls, 1, reason: 'アプリを開いたとき');
    final tabs = h.container.read(selectedTabProvider.notifier);

    tabs.select(MainTab.schedule);
    await tester.pumpAndSettle();
    expect(repo.listCalls, 1, reason: 'ほかのタブでは取り直さない');

    tabs.select(MainTab.submit);
    await tester.pumpAndSettle();
    expect(repo.listCalls, 2);

    tabs.select(MainTab.listings);
    await tester.pumpAndSettle();
    expect(repo.listCalls, 3);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(repo.listCalls, 4);
  });
}
