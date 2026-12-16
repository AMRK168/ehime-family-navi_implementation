import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/features/submission/event_submit_screen.dart';
import 'package:ehime_navi_app/features/submission/submission_providers.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'harness.dart';

// 掲載申請(EventSubmitScreen)のテストで共用する準備。

/// 申請フォームに入れる連絡先の電話番号。
const String kTestPhone = '089-123-4567';

/// 「イベント掲載」タブの申請画面を開く。[resubmit] があれば再申請の元として渡す。
Future<(TestHarness, FakeSubmissionRepository)> openSubmitScreen(
  WidgetTester tester, {
  Event? resubmit,
  FakeThreadRepository? threads,
}) async {
  useTallScreen(tester);
  final repo = FakeSubmissionRepository();
  final h = await TestHarness.create(
    overrides: [
      submissionRepositoryProvider.overrideWithValue(repo),
      threadRepositoryProvider.overrideWithValue(
        threads ?? FakeThreadRepository(),
      ),
      currentUserIdProvider.overrideWithValue('u1'),
    ],
  );
  h.container.read(selectedTabProvider.notifier).select(MainTab.submit);
  if (resubmit != null) {
    h.container.read(resubmitSourceProvider.notifier).set(resubmit);
  }
  await tester.pumpWidget(h.app(const EventSubmitScreen()));
  await tester.pump();
  return (h, repo);
}

/// ラベル [label] の入力欄に [text] を入れる。
Future<void> typeInto(WidgetTester tester, String label, String text) =>
    tester.enterText(find.widgetWithText(TextFormField, label), text);

/// 開始日: 日付の選択画面を開き、そのまま OK(今日)。
Future<void> pickStartToday(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(InkWell, '開始日'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}
