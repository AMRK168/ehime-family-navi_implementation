import 'dart:async';

import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/features/thread/thread_providers.dart';
import 'package:ehime_navi_app/features/thread/thread_screen.dart';
import 'package:ehime_navi_app/features/thread/widgets/message_bubble.dart';
import 'package:ehime_navi_app/features/thread/widgets/thread_input_bar.dart';
import 'package:ehime_navi_app/models/thread.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

const _threadId = 'sub_1';
final _operatorAt = DateTime.utc(2026, 12, 5, 1);

List<ThreadMessage> _messages() => [
  ThreadMessage(
    messageId: 'm1',
    from: ThreadMessageFrom.system,
    kind: ThreadMessageKind.status,
    body: '申請を受け付けました。運営が内容を確認します',
    createdAt: DateTime.utc(2026, 12, 1),
  ),
  ThreadMessage(
    messageId: 'm2',
    from: ThreadMessageFrom.applicant,
    kind: ThreadMessageKind.request,
    body: '相談\n駐車場はありますか',
    requestId: 'req_1',
    createdAt: DateTime.utc(2026, 12, 2),
    mine: true,
  ),
  ThreadMessage(
    messageId: 'm3',
    from: ThreadMessageFrom.applicant,
    kind: ThreadMessageKind.text,
    body: '別の端末から失礼します',
    createdAt: DateTime.utc(2026, 12, 3),
  ),
  ThreadMessage(
    messageId: 'm4',
    from: ThreadMessageFrom.operator,
    kind: ThreadMessageKind.text,
    body: '駐車場は20台あります',
    createdAt: _operatorAt,
  ),
];

Future<(TestHarness, FakeThreadRepository)> _open(WidgetTester tester) async {
  useTallScreen(tester);
  final repo = FakeThreadRepository(
    threads: [
      ThreadSummary(
        threadId: _threadId,
        title: '朝市まつり',
        submissionStatus: ThreadSubmissionStatus.published,
        eventId: 'e1',
        createdAt: DateTime.utc(2026, 12, 1),
        lastMessageAt: _operatorAt,
        lastOperatorMessageAt: _operatorAt,
      ),
    ],
  );
  repo.messagesByThread[_threadId] = _messages();
  final h = await TestHarness.create(
    overrides: [
      threadRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue('u1'),
    ],
  );
  h.container.listen(unreadThreadIdsProvider, (_, _) {});
  await h.container.read(threadsProvider.future);
  expect(h.container.read(unreadThreadIdsProvider), {_threadId});
  await tester.pumpWidget(
    h.app(const ThreadScreen(threadId: _threadId, title: '仮の見出し')),
  );
  await tester.pumpAndSettle();
  return (h, repo);
}

Alignment _alignOf(WidgetTester tester, String body) => tester
    .widget<Align>(
      find.ancestor(of: find.text(body), matching: find.byType(Align)).first,
    )
    .alignment
    .resolve(TextDirection.ltr);

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  testWidgets('見出し・状態と、運営は左・自分は右・自動の知らせは中央に並ぶ', (tester) async {
    await _open(tester);

    expect(find.text('朝市まつり'), findsOneWidget, reason: '一覧のタイトルを使う');
    expect(find.text('掲載中'), findsOneWidget);
    final notice = tester.widget<Text>(
      find.text('申請を受け付けました。運営が内容を確認します'),
    );
    expect(notice.textAlign, TextAlign.center, reason: '知らせは中央に小さく');
    expect(_alignOf(tester, '駐車場は20台あります'), Alignment.centerLeft);
    expect(_alignOf(tester, '相談\n駐車場はありますか'), Alignment.centerRight);
    expect(_alignOf(tester, '別の端末から失礼します'), Alignment.centerRight);
    expect(find.text(MessageBubble.operatorLabel), findsOneWidget);
    expect(find.text(MessageBubble.otherDeviceLabel), findsOneWidget);
    expect(find.text(MessageBubble.requestLabel), findsOneWidget);
    expect(find.text(ThreadInputBar.hint), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.maxLength, 1000);
  });

  testWidgets('開いたら最新のメッセージの日時まで既読にする', (tester) async {
    final (h, _) = await _open(tester);
    expect(h.container.read(threadLastSeenProvider)[_threadId], _operatorAt);
    expect(h.container.read(unreadThreadIdsProvider), isEmpty);
    expect(h.prefs.getString('thread_last_seen'), contains(_threadId));
  });

  testWidgets('送信: 送信中は押せず、送ったメッセージが右に出る', (tester) async {
    final (_, repo) = await _open(tester);
    final gate = Completer<void>();
    repo.sendGate = gate;

    await tester.enterText(find.byType(TextField), ' 当日の雨天時は? ');
    await tester.pump();
    await tester.tap(find.byTooltip('送信'));
    await tester.pump();
    expect(repo.sent.single.body, '当日の雨天時は?');
    final button = tester.widget<IconButton>(find.byType(IconButton));
    expect(button.onPressed, isNull, reason: '送信中は押せない');
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

    gate.complete();
    await tester.pumpAndSettle();
    expect(_alignOf(tester, '当日の雨天時は?'), Alignment.centerRight);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('送信の失敗(429)はサーバーの文言を出し、入力は残す', (tester) async {
    const message = '1日に送れるのは30件までです。明日以降にお送りください';
    final (_, repo) = await _open(tester);
    repo.sendError = const ApiException(
      code: 'RATE_LIMITED',
      message: message,
      status: 429,
    );

    await tester.enterText(find.byType(TextField), 'もう1件');
    await tester.pump();
    await tester.tap(find.byTooltip('送信'));
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'もう1件');
  });

  testWidgets('空のときは送信できない', (tester) async {
    final (_, repo) = await _open(tester);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    await tester.tap(find.byTooltip('送信'));
    await tester.pump();
    expect(repo.sent, isEmpty);
  });

  testWidgets('10分ごとと、画面を引いたときに取り直す', (tester) async {
    final (_, repo) = await _open(tester);
    final initial = repo.messagesCalls;

    await tester.pump(ThreadScreen.refreshInterval);
    await tester.pumpAndSettle();
    expect(repo.messagesCalls, initial + 1);

    await tester.fling(
      find.text('申請を受け付けました。運営が内容を確認します'),
      // 縦長の画面なので、引き下げの判定(表示域の高さの割合)を超えるだけ大きく引く。
      const Offset(0, 1500),
      1000,
    );
    await tester.pumpAndSettle();
    expect(repo.messagesCalls, initial + 2);
  });

  testWidgets('見られないスレッドはエラーと再試行を出す', (tester) async {
    useTallScreen(tester);
    final h = await TestHarness.create(
      overrides: [
        threadRepositoryProvider.overrideWithValue(FakeThreadRepository()),
        currentUserIdProvider.overrideWithValue('u1'),
      ],
    );
    await tester.pumpWidget(
      h.app(const ThreadScreen(threadId: 'nope', title: '見出し')),
    );
    await tester.pumpAndSettle();
    expect(find.text('見出し'), findsOneWidget);
    expect(find.text('見つかりませんでした'), findsOneWidget);
    expect(find.text('再試行'), findsOneWidget);
  });
}
