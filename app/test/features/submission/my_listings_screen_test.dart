import 'package:ehime_navi_app/features/common/widgets/choice_buttons.dart';
import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/core/session/business_providers.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/core/util/date_codec.dart';
import 'package:ehime_navi_app/features/common/format/recurrence_format.dart';
import 'package:ehime_navi_app/features/submission/listing_actions.dart';
import 'package:ehime_navi_app/features/submission/listing_request_sheet.dart';
import 'package:ehime_navi_app/features/submission/my_listings_screen.dart';
import 'package:ehime_navi_app/features/submission/schedule_edit_sheet.dart';
import 'package:ehime_navi_app/features/submission/submission_providers.dart';
import 'package:ehime_navi_app/features/submission/widgets/listing_tile.dart';
import 'package:ehime_navi_app/features/thread/thread_screen.dart';
import 'package:ehime_navi_app/features/thread/widgets/message_bubble.dart';
import 'package:ehime_navi_app/features/thread/widgets/unread_dot.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:ehime_navi_app/models/thread.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import '../support/listings_harness.dart';

ThreadSummary _thread(String id, String eventId, {DateTime? lastOperator}) =>
    ThreadSummary(
      threadId: id,
      title: '朝市まつり',
      submissionStatus: ThreadSubmissionStatus.published,
      eventId: eventId,
      createdAt: DateTime.utc(2026, 12, 1),
      lastMessageAt: lastOperator ?? DateTime.utc(2026, 12, 1),
      lastOperatorMessageAt: lastOperator ?? DateTime.utc(2026, 12, 1),
    );

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  testWidgets('状態(掲載中 / 掲載終了 / 取り下げ)・残り日数・操作ボタン', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [
        listingEvent('e1', '朝市まつり'),
        listingEvent('e2', 'もうすぐ終わる催し', expiresIn: 5),
        listingEvent('e3', '終わった催し', expiresIn: -1, expired: true),
        listingEvent('e4', '取り下げた催し', status: 'withdrawn'),
      ];
    await openMyListings(tester, repo);

    expect(find.text(MyListingsScreen.headerNote), findsOneWidget);
    expect(find.text('掲載中'), findsNWidgets(2));
    expect(find.text('掲載終了'), findsOneWidget);
    expect(find.text('取り下げ'), findsNWidgets(3), reason: '状態1つ + 掲載中2件のボタン');
    expect(find.text('あと5日で掲載が終わります'), findsOneWidget);
    expect(
      find.textContaining('で掲載が終わります'),
      findsOneWidget,
      reason: '60日先は出さない',
    );
    // 掲載中の2件だけ日程の変更・取り下げができる。再申請は終わりが近い・終わった・取り下げた3件。
    expect(find.text('日程・お休みを変更'), findsNWidgets(2));
    expect(find.widgetWithText(TextButton, '取り下げ'), findsNWidgets(2));
    expect(find.text('再申請'), findsNWidgets(3));
    expect(find.text(ListingTile.contactLabel), findsNWidgets(4));
  });

  testWidgets('403 なら権限を取り直してタブを隠し「事業者の権限がありません」', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true);
    useTallScreen(tester);
    final h = await TestHarness.create(
      overrides: [
        businessRepositoryProvider.overrideWithValue(repo),
        threadRepositoryProvider.overrideWithValue(FakeThreadRepository()),
        currentUserIdProvider.overrideWithValue('u1'),
      ],
    );
    h.container.listen(mainTabsProvider, (_, _) {});
    await h.container.read(isBusinessProvider.future);
    expect(h.container.read(mainTabsProvider), contains(MainTab.listings));

    repo
      ..isBusiness = false
      ..listingsError = const ApiException(
        code: 'FORBIDDEN',
        message: 'この操作はできません',
        status: 403,
      );
    await tester.pumpWidget(h.app(const MyListingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('事業者の権限がありません'), findsOneWidget);
    expect(
      h.container.read(mainTabsProvider),
      isNot(contains(MainTab.listings)),
    );
  });

  testWidgets('日程の変更: お休みの日を足すと closedDates だけ送り、listing_edited を記録', (
    tester,
  ) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')];
    final h = await openMyListings(tester, repo);

    await tester.tap(find.text('日程・お休みを変更'));
    await tester.pumpAndSettle();
    expect(find.text(ScheduleEditSheet.extendNote), findsOneWidget);
    await tester.tap(find.text('お休みの日を追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final update = repo.scheduleUpdates.single;
    expect(update.eventId, 'e1');
    expect(update.patch.toJson(), {
      'closedDates': [formatYmd(inDays(3))],
    });
    expect(h.logsOf('listing_edited').single['payload'], {'eventId': 'e1'});
    expect(find.text('日程を更新しました'), findsOneWidget);
  });

  testWidgets('日程の変更: 時間を「未定」にすると hours だけ送る。失敗はサーバーの文言を出す', (tester) async {
    const serverMessage = '開催期間を延ばす・別の日に移す変更は、「運営への連絡」から変更の申請をしてください';
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')]
      ..scheduleError = const ApiException(
        code: 'VALIDATION_ERROR',
        message: serverMessage,
        status: 400,
      );
    await openMyListings(tester, repo);

    await tester.tap(find.text('日程・お休みを変更'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未定'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(repo.scheduleUpdates.single.patch.toJson(), {
      'hours': {'mode': 'unknown'},
    });
    expect(find.text(serverMessage), findsOneWidget);
    expect(find.byType(ScheduleEditSheet), findsOneWidget, reason: '失敗したら閉じない');
  });

  testWidgets('隔週の掲載: 一覧に決まりと次回、日程の変更は今の決まりで始まり、変えたら recurrence だけ送る', (
    tester,
  ) async {
    final start = inDays(3);
    final key = EventHours.weekdayKeyOf(start);
    final day = EventHours.weekdayLabels[key]!;
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [
        listingEvent(
          'e1',
          'オープンキャンパス',
          recurrence: EventRecurrence.biweekly([key]),
          openDates: [start],
        ),
      ];
    await openMyListings(tester, repo);
    expect(find.text('隔週$day曜(次回 ${formatOpenDay(start)})'), findsOneWidget);

    await tester.tap(find.text('日程・お休みを変更'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceButton>(find.widgetWithText(ChoiceButton, '隔週'))
          .selected,
      isTrue,
    );
    expect(
      find.text('開催日: ${DateFormat('M/d(E)', 'ja_JP').format(start)}(全1日)'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(ChoiceButton, '毎週'));
    await tester.pump();
    expect(
      find.textContaining('(全2日)'),
      findsOneWidget,
      reason: '期間は8日なので毎週なら2日',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(repo.scheduleUpdates.single.patch.toJson(), {
      'recurrence': {
        'type': 'weekly',
        'weekdays': [key],
      },
    });
  });

  testWidgets('変更の申請: 事前の予約を選べる(変えない なら送らない)', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')];
    await openMyListings(tester, repo);

    await tester.tap(find.text(ListingTile.contactLabel));
    await tester.pumpAndSettle();
    expect(find.text('変えない'), findsOneWidget);
    await tester.tap(find.text('必要'));
    await tester.pump();
    await tester.tap(find.text('送る'));
    await tester.pumpAndSettle();
    expect(repo.createdRequests.single.draft.toJson(), {
      'type': 'change',
      'changes': {'reservationRequired': true},
    });
  });

  testWidgets('変更の申請: 入力した項目だけ送る。空なら送らない。送ったら応答の threadId のスレッドへ進む', (
    tester,
  ) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')]
      ..requestThreadId = 'sub_e1';
    final threads = FakeThreadRepository(threads: [_thread('sub_e1', 'e1')]);
    threads.messagesByThread['sub_e1'] = [
      ThreadMessage(
        messageId: 'm1',
        from: ThreadMessageFrom.applicant,
        kind: ThreadMessageKind.request,
        body: '変更の申請:\nイベント名: 朝市まつり2027',
        createdAt: DateTime.utc(2026, 12, 10),
        mine: true,
      ),
    ];
    await openMyListings(tester, repo, threads: threads);

    await tester.tap(find.text(ListingTile.contactLabel));
    await tester.pumpAndSettle();
    expect(find.text('送った連絡'), findsNothing, reason: '履歴はスレッドに移した');
    expect(
      find.text(ListingRequestSheet.title),
      findsNWidgets(2),
      reason: '見出し + 一覧のボタン',
    );
    expect(find.text(ListingRequestSheet.consultNote), findsOneWidget);
    expect(find.text('相談'), findsNothing, reason: '相談はスレッドから送る');
    expect(find.widgetWithText(TextFormField, '相談の内容'), findsNothing);

    await tester.tap(find.text('送る'));
    await tester.pumpAndSettle();
    expect(find.text('変更する項目を1つ以上入力してください'), findsOneWidget);
    expect(repo.createdRequests, isEmpty);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'イベント名'),
      '朝市まつり2027',
    );
    await tester.tap(find.text('〜3,000円'));
    await tester.tap(find.text('送る'));
    await tester.pumpAndSettle();

    final sent = repo.createdRequests.single;
    expect(sent.eventId, 'e1');
    expect(sent.draft.toJson(), {
      'type': 'change',
      'changes': {'title': '朝市まつり2027', 'priceBand': 'upTo3000'},
    });
    expect(find.text(ListingRequestSheet.sentMessage), findsOneWidget);
    expect(find.byType(ListingRequestSheet), findsNothing, reason: 'シートは閉じる');
    final screen = tester.widget<ThreadScreen>(find.byType(ThreadScreen));
    expect(screen.threadId, 'sub_e1');
    expect(find.text(MessageBubble.requestLabel), findsOneWidget);
  });

  testWidgets('変更の申請: 応答に threadId が無ければ案内だけ出す', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')];
    await openMyListings(tester, repo);

    await tester.tap(find.text(ListingTile.contactLabel));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'イベント名'),
      '朝市まつり2027',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'ひとこと(任意)'),
      '来年の分です',
    );
    await tester.tap(find.text('送る'));
    await tester.pumpAndSettle();

    expect(repo.createdRequests.single.draft.toJson(), {
      'type': 'change',
      'changes': {'title': '朝市まつり2027'},
      'message': '来年の分です',
    });
    expect(find.text(ListingRequestSheet.sentMessage), findsOneWidget);
    expect(find.byType(ThreadScreen), findsNothing);
  });

  testWidgets('運営とのやりとり: 未読の印を出し、押すとそのイベントのスレッドを開く', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり'), listingEvent('e2', '親子工作')];
    final threads = FakeThreadRepository(
      threads: [
        _thread('sub_e1', 'e1', lastOperator: DateTime.utc(2026, 12, 12)),
        _thread('sub_e2', 'e2'),
      ],
    );
    threads.messagesByThread['sub_e1'] = [
      ThreadMessage(
        messageId: 'm1',
        from: ThreadMessageFrom.operator,
        kind: ThreadMessageKind.text,
        body: '駐車場は使えます',
        createdAt: DateTime.utc(2026, 12, 12),
      ),
    ];
    await openMyListings(tester, repo, threads: threads);

    expect(find.text(ListingTile.threadLabel), findsNWidgets(2));
    expect(find.byType(UnreadDot), findsOneWidget, reason: 'e1 だけ未読');

    await tester.tap(find.text(ListingTile.threadLabel).first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<ThreadScreen>(find.byType(ThreadScreen)).threadId,
      'sub_e1',
    );
    expect(find.text('駐車場は使えます'), findsOneWidget);

    // 開いたので既読になり、戻ると印が消える。
    await tester.tap(
      find.byType(BackButton),
    ); // 日本語では pageBack が使えない(Back のツールチップを探すため)
    await tester.pumpAndSettle();
    expect(find.byType(UnreadDot), findsNothing);
  });

  testWidgets('運営とのやりとり: スレッドが見つからなければ案内を出す', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')];
    await openMyListings(tester, repo);

    await tester.tap(find.text(ListingTile.threadLabel));
    await tester.pumpAndSettle();
    expect(find.text(kThreadNotFoundMessage), findsOneWidget);
    expect(find.byType(ThreadScreen), findsNothing);
  });

  testWidgets('変更の申請:「運営とのやりとりを開く」でシートを閉じ、そのイベントのスレッドを開く', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')];
    final threads = FakeThreadRepository(threads: [_thread('sub_e1', 'e1')]);
    await openMyListings(tester, repo, threads: threads);

    await tester.tap(find.text(ListingTile.contactLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ListingRequestSheet.openThreadLabel));
    await tester.pumpAndSettle();

    expect(find.byType(ListingRequestSheet), findsNothing, reason: 'シートは閉じる');
    expect(
      tester.widget<ThreadScreen>(find.byType(ThreadScreen)).threadId,
      'sub_e1',
    );
    expect(repo.createdRequests, isEmpty);
  });

  testWidgets('変更の申請:「運営とのやりとりを開く」でスレッドが見つからなければ案内を出す', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')];
    await openMyListings(tester, repo);

    await tester.tap(find.text(ListingTile.contactLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ListingRequestSheet.openThreadLabel));
    await tester.pumpAndSettle();

    expect(find.byType(ListingRequestSheet), findsNothing);
    expect(find.text(kThreadNotFoundMessage), findsOneWidget);
    expect(find.byType(ThreadScreen), findsNothing);
  });

  testWidgets('取り下げ: 確認のあと withdraw を呼ぶ', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')];
    await openMyListings(tester, repo);

    await tester.tap(find.widgetWithText(TextButton, '取り下げ'));
    await tester.pumpAndSettle();
    expect(find.text('掲載を取り下げますか?'), findsOneWidget);
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(repo.withdrawn, isEmpty);

    await tester.tap(find.widgetWithText(TextButton, '取り下げ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取り下げる'));
    await tester.pumpAndSettle();
    expect(repo.withdrawn, ['e1']);
    expect(find.text('掲載を取り下げました'), findsOneWidget);
  });

  testWidgets('再申請: 元のイベントを渡して「イベント掲載」タブへ移る', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e3', '終わった催し', expiresIn: -1, expired: true)];
    final h = await openMyListings(tester, repo);

    await tester.tap(find.text('再申請'));
    await tester.pump();
    expect(h.container.read(resubmitSourceProvider)?.eventId, 'e3');
    expect(h.container.read(selectedTabProvider), MainTab.submit);
  });
}
