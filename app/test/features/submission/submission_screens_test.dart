import 'package:ehime_navi_app/features/common/widgets/choice_buttons.dart';
import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/core/util/date_codec.dart';
import 'package:ehime_navi_app/features/submission/event_submit_screen.dart';
import 'package:ehime_navi_app/features/submission/submission_providers.dart';
import 'package:ehime_navi_app/features/submission/widgets/recurrence_form_field.dart';
import 'package:ehime_navi_app/features/submission/widgets/resubmit_banner.dart';
import 'package:ehime_navi_app/features/submission/widgets/submission_history_section.dart';
import 'package:ehime_navi_app/features/submission/widgets/submit_done_view.dart';
import 'package:ehime_navi_app/features/thread/thread_providers.dart';
import 'package:ehime_navi_app/features/thread/thread_screen.dart';
import 'package:ehime_navi_app/features/thread/widgets/unread_dot.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:ehime_navi_app/models/price_band.dart';
import 'package:ehime_navi_app/models/thread.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

const _phone = '089-123-4567';

Future<(TestHarness, FakeSubmissionRepository)> _open(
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

Future<void> _type(WidgetTester tester, String label, String text) =>
    tester.enterText(find.widgetWithText(TextFormField, label), text);

/// 開始日: 日付の選択画面を開き、そのまま OK(今日)。
Future<void> _pickStartToday(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(InkWell, '開始日'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  testWidgets('未入力・参加費・掲載可否の未選択では送信できない。submission_started は1回', (
    tester,
  ) async {
    final (h, repo) = await _open(tester);
    expect(find.text('イベント掲載には運営の確認が必要です。申請後、運営からご連絡のうえ掲載します'), findsOneWidget);
    expect(find.text(kListingPeriodNotice), findsOneWidget);
    expect(find.text('掲載者コードをお持ちの方はこちら'), findsNothing);
    expect(find.text('参加費(1人あたり・大人も子どもも同じ目安)'), findsOneWidget);
    for (final band in PriceBand.submittable) {
      expect(find.text(PriceBand.labelOf(band)), findsOneWidget);
    }
    expect(find.text('料金不明'), findsNothing, reason: '申請では選べない');
    expect(h.logsOf('submission_started'), hasLength(1));

    await tester.tap(find.text('申請する'));
    await tester.pump();
    expect(find.text('イベント名を入力してください'), findsOneWidget);
    expect(find.text('開始日を選んでください'), findsOneWidget);
    expect(find.text('参加費を選んでください'), findsOneWidget);
    expect(find.text('掲載の可否を選んでください'), findsOneWidget);
    expect(find.text('事前の予約が必要かどうかを選んでください'), findsOneWidget);
    expect(find.text('連絡先の電話番号を入力してください'), findsOneWidget);
    expect(repo.calls, isEmpty);
  });

  testWidgets('開催日の決め方: 開催日が1日も無ければ送信できない。決まりと事前の予約を送る', (tester) async {
    final (_, repo) = await _open(tester);
    final today = DateTime.now();
    final todayKey = EventHours.weekdayKeyOf(today);
    final otherKey = EventHours.weekdayKeyOf(
      today.add(const Duration(days: 1)),
    );
    Finder weekdayChip(String key) =>
        find.widgetWithText(ChoiceButton, EventHours.weekdayLabels[key]!);

    await _type(tester, 'イベント名', '朝市まつり');
    await _type(tester, '場所', '松山城');
    await _type(tester, '説明(短文)', '地元の朝市です');
    await _type(tester, '連絡先の電話番号(必須)', _phone);
    await _pickStartToday(tester);
    expect(
      find.text('開催日: ${DateFormat('M/d(E)', 'ja_JP').format(today)}(全1日)'),
      findsOneWidget,
    );

    // 1日だけの催しで、今日と違う曜日を選ぶ → 開催日が無い。
    await tester.tap(find.widgetWithText(ChoiceButton, '毎週'));
    await tester.pump();
    await tester.tap(weekdayChip(otherKey));
    await tester.pump();
    expect(find.text(kNoOpenDaysMessage), findsOneWidget);
    await tester.tap(find.text('体験無料'));
    await tester.tap(find.text('必要(参加の前に主催者へ申し込む)'));
    await tester.tap(find.text('掲載しない(運営連絡用のみ)'));
    await tester.pump();
    await tester.tap(find.text('申請する'));
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty, reason: '開催日が無いので送らない');
    expect(find.text(kNoOpenDaysMessage), findsOneWidget, reason: '同じ文を2回出さない');

    await tester.tap(weekdayChip(otherKey));
    await tester.pump();
    await tester.tap(weekdayChip(todayKey));
    await tester.pump();
    expect(find.text(kNoOpenDaysMessage), findsNothing);
    await tester.tap(find.text('申請する'));
    await tester.pumpAndSettle();

    final draft = repo.submitted!.eventDraft.toJson();
    expect(draft['recurrence'], {
      'type': 'weekly',
      'weekdays': [todayKey],
    });
    expect(draft['reservationRequired'], isTrue);
  });

  testWidgets('再申請: 「日付を選ぶ」は決め方だけコピーし、日付は空にする', (tester) async {
    final previous = Event(
      eventId: 'evt_old',
      title: '体験会',
      source: EventSource.userSubmitted,
      recurrence: EventRecurrence.dates([DateTime(2026, 9, 5)]),
      reservationRequired: false,
    );
    await _open(tester, resubmit: previous);
    final chip = tester.widget<ChoiceButton>(
      find.widgetWithText(ChoiceButton, '日付を選ぶ'),
    );
    expect(chip.selected, isTrue);
    expect(find.byType(InputChip), findsNothing);
    expect(find.text('開催日を追加'), findsOneWidget);
  });

  testWidgets('入力 → 申請 → 完了表示。日付だけ・料金帯・時間を送り、電話番号は残らない', (tester) async {
    final threads = FakeThreadRepository();
    final (h, repo) = await _open(tester, threads: threads);
    // アプリではタブのアイコンが一覧を見続けている。
    h.container.listen(threadsProvider, (_, _) {});
    await tester.pump();
    final listCallsBefore = threads.listCalls;

    await _type(tester, 'イベント名', '朝市まつり');
    await _type(tester, '場所', '松山城');
    await _type(tester, '説明(短文)', '地元の朝市です');
    await _type(tester, '時間の補足(任意)', '最終受付は11:30');
    await _type(tester, '連絡先の電話番号(必須)', _phone);
    await _pickStartToday(tester);
    // 毎日同じ: 時間を追加 → 開始(10:00)→ 終了(17:00)。
    await tester.tap(find.text('毎日同じ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('時間を追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('10:00〜17:00'), findsOneWidget);
    await tester.tap(find.text('体験無料'));
    await tester.tap(find.text('不要(当日そのまま参加できる)'));
    await tester.tap(find.text('掲載しない(運営連絡用のみ)'));
    await tester.pump();

    await tester.tap(find.text('申請する'));
    await tester.pumpAndSettle();

    expect(find.text('申請を受け付けました'), findsOneWidget);
    expect(find.text(SubmitDoneView.historyNote), findsOneWidget);
    expect(threads.listCalls, listCallsBefore + 1, reason: '申請の履歴を取り直す');
    final sent = repo.submitted!;
    final draft = sent.eventDraft.toJson();
    final today = DateTime.now();
    expect(draft['startDate'], formatYmd(today));
    expect(draft['startDate'], isNot(contains('T')), reason: '時刻は送らない');
    expect(draft.containsKey('endDate'), isFalse, reason: '1日だけなら終了日は空');
    expect(draft['priceBand'], PriceBand.free);
    expect(draft['hours'], {
      'mode': 'daily',
      'slots': [
        {'open': '10:00', 'close': '17:00'},
      ],
    });
    expect(draft['closedDates'], isEmpty);
    expect(draft['recurrence'], {'type': 'daily'});
    expect(draft['reservationRequired'], isFalse);
    expect(draft['hoursNote'], '最終受付は11:30');
    expect(draft['title'], '朝市まつり');
    expect(sent.applicantContact, _phone);
    expect(sent.phonePublishAllowed, isFalse);
    expect(sent.previousEventId, isNull);
    expect(sent.eventDraft.imageKey, isNull);

    expect(h.logsOf('submission_completed').single['payload'], {
      'hasImage': false,
      'phonePublishAllowed': false,
    });
    final stored = [
      for (final k in h.prefs.getKeys()) '$k=${h.prefs.get(k)}',
    ].join('\n');
    expect(stored, isNot(contains('089')));

    // フォームを初期化して続けて申請できる。
    await tester.tap(find.text('続けて申請する'));
    await tester.pumpAndSettle();
    expect(find.text('申請する'), findsOneWidget);
    final title = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'イベント名'),
    );
    expect(title.controller!.text, isEmpty);
    expect(h.logsOf('submission_started'), hasLength(2));
  });

  testWidgets('申請の履歴: スレッドが無ければ出さない', (tester) async {
    final threads = FakeThreadRepository();
    await _open(tester, threads: threads);
    await tester.pumpAndSettle();
    expect(threads.listCalls, 1);
    expect(find.text(SubmissionHistorySection.heading), findsNothing);
  });

  testWidgets('申請の履歴: 状態と未読の印を出し、押すとスレッドを開いて既読にする', (tester) async {
    ThreadSummary thread(
      String id,
      String title,
      String status, {
      DateTime? op,
    }) => ThreadSummary(
      threadId: id,
      title: title,
      submissionStatus: status,
      createdAt: DateTime.utc(2026, 12, 1),
      lastMessageAt: op ?? DateTime.utc(2026, 12, 1),
      lastOperatorMessageAt: op ?? DateTime.utc(2026, 12, 1),
    );
    final threads = FakeThreadRepository(
      threads: [
        thread('t1', '朝市まつり', ThreadSubmissionStatus.received),
        thread(
          't2',
          '親子工作',
          ThreadSubmissionStatus.published,
          op: DateTime.utc(2026, 12, 5),
        ),
        thread(
          't3',
          '夜の催し',
          ThreadSubmissionStatus.rejected,
          op: DateTime.utc(2026, 12, 6),
        ),
      ],
    );
    threads.messagesByThread['t2'] = [
      ThreadMessage(
        messageId: 'm1',
        from: ThreadMessageFrom.system,
        kind: ThreadMessageKind.status,
        body: '承認しました。掲載を始めました',
        createdAt: DateTime.utc(2026, 12, 5),
      ),
    ];
    final (h, _) = await _open(tester, threads: threads);
    await tester.pumpAndSettle();

    expect(find.text(SubmissionHistorySection.heading), findsOneWidget);
    expect(find.text('確認中'), findsOneWidget);
    expect(find.text('掲載中'), findsOneWidget);
    expect(find.text('見送り'), findsOneWidget);
    expect(
      find.byType(UnreadDot),
      findsNWidgets(2),
      reason: '受付の知らせだけの t1 は未読にしない',
    );

    await tester.tap(find.text('親子工作'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ThreadScreen>(find.byType(ThreadScreen)).threadId,
      't2',
    );
    await tester.tap(
      find.byType(BackButton),
    ); // 日本語では pageBack が使えない(Back のツールチップを探すため)
    await tester.pumpAndSettle();
    expect(find.byType(UnreadDot), findsOneWidget, reason: 't2 は既読になった');
    expect(h.prefs.getString('thread_last_seen'), contains('t2'));
  });

  testWidgets('時間の補足は60字まで', (tester) async {
    await _open(tester);
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.widgetWithText(TextFormField, '時間の補足(任意)'),
        matching: find.byType(TextField),
      ),
    );
    expect(field.maxLength, 60);
  });

  testWidgets('再申請: 前回の内容をコピー(日付は空)し、previousEventId を送る', (tester) async {
    final todayKey = EventHours.weekdayKeyOf(DateTime.now());
    final previous = Event(
      eventId: 'evt_old',
      title: '親子工作教室',
      source: EventSource.userSubmitted,
      locationName: '松山市民会館',
      description: '木工を体験',
      startDate: DateTime(2026, 9, 1),
      endDate: DateTime(2026, 11, 30),
      priceBand: PriceBand.upTo3000,
      hours: const EventHours.daily([TimeSlot(open: '09:00', close: '12:00')]),
      hoursNote: '最終受付は11:00',
      // 今日の曜日の隔週にしておく(開始日を今日にしたとき開催日が1日になる)。
      recurrence: EventRecurrence.biweekly([todayKey]),
      reservationRequired: true,
    );
    final (h, repo) = await _open(tester, resubmit: previous);

    expect(find.text(ResubmitBanner.label), findsOneWidget);
    String textOf(String label) => tester
        .widget<TextFormField>(find.widgetWithText(TextFormField, label))
        .controller!
        .text;
    expect(textOf('イベント名'), '親子工作教室');
    expect(textOf('場所'), '松山市民会館');
    expect(textOf('説明(短文)'), '木工を体験');
    expect(textOf('時間の補足(任意)'), '最終受付は11:00');
    expect(find.text('9:00〜12:00'), findsOneWidget);
    expect(find.text('選択してください'), findsNWidgets(2), reason: '開始日・終了日は空');

    await _type(tester, '連絡先の電話番号(必須)', _phone);
    await _pickStartToday(tester);
    await tester.tap(find.text('掲載してよい'));
    await tester.pump();
    await tester.tap(find.text('申請する'));
    await tester.pumpAndSettle();

    final sent = repo.submitted!;
    expect(sent.previousEventId, 'evt_old');
    expect(sent.eventDraft.priceBand, PriceBand.upTo3000);
    expect(sent.eventDraft.hours.slots.single.open, '09:00');
    expect(sent.eventDraft.recurrence.toJson(), {
      'type': 'biweekly',
      'weekdays': [todayKey],
    });
    expect(sent.eventDraft.reservationRequired, isTrue, reason: '事前の予約もコピー');
    expect(h.container.read(resubmitSourceProvider), isNull);
  });
}
