import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/core/session/business_providers.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/core/util/date_codec.dart';
import 'package:ehime_navi_app/features/submission/my_listings_screen.dart';
import 'package:ehime_navi_app/features/submission/schedule_edit_sheet.dart';
import 'package:ehime_navi_app/features/submission/submission_providers.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:ehime_navi_app/models/listing_request.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

final _today = DateTime(
  DateTime.now().year,
  DateTime.now().month,
  DateTime.now().day,
);
DateTime _inDays(int n) => DateTime(_today.year, _today.month, _today.day + n);

Event _event(
  String id,
  String title, {
  int expiresIn = 60,
  String status = 'published',
  bool expired = false,
}) => Event(
  eventId: id,
  title: title,
  source: EventSource.userSubmitted,
  locationName: '松山城',
  description: '説明',
  startDate: _inDays(3),
  endDate: _inDays(10),
  hours: const EventHours.daily([TimeSlot(open: '10:00', close: '17:00')]),
  submissionStatus: status,
  expiresAt: _inDays(expiresIn),
  expired: expired,
);

Future<TestHarness> _open(WidgetTester tester, FakeBusinessRepository repo) async {
  useTallScreen(tester);
  final h = await TestHarness.create(
    overrides: [
      businessRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue('u1'),
    ],
  );
  await tester.pumpWidget(h.app(const MyListingsScreen()));
  await tester.pumpAndSettle();
  return h;
}

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  testWidgets('状態(掲載中 / 掲載終了 / 取り下げ)・残り日数・操作ボタン', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [
        _event('e1', '朝市まつり'),
        _event('e2', 'もうすぐ終わる催し', expiresIn: 5),
        _event('e3', '終わった催し', expiresIn: -1, expired: true),
        _event('e4', '取り下げた催し', status: 'withdrawn'),
      ];
    await _open(tester, repo);

    expect(find.text(MyListingsScreen.headerNote), findsOneWidget);
    expect(find.text('掲載中'), findsNWidgets(2));
    expect(find.text('掲載終了'), findsOneWidget);
    expect(find.text('取り下げ'), findsNWidgets(3), reason: '状態1つ + 掲載中2件のボタン');
    expect(find.text('あと5日で掲載が終わります'), findsOneWidget);
    expect(find.textContaining('で掲載が終わります'), findsOneWidget, reason: '60日先は出さない');
    // 掲載中の2件だけ日程の変更・取り下げができる。再申請は終わりが近い・終わった・取り下げた3件。
    expect(find.text('日程・お休みを変更'), findsNWidgets(2));
    expect(find.widgetWithText(TextButton, '取り下げ'), findsNWidgets(2));
    expect(find.text('再申請'), findsNWidgets(3));
    expect(find.text('運営への連絡'), findsNWidgets(4));
  });

  testWidgets('403 なら権限を取り直してタブを隠し「事業者の権限がありません」', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true);
    useTallScreen(tester);
    final h = await TestHarness.create(
      overrides: [
        businessRepositoryProvider.overrideWithValue(repo),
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
    expect(h.container.read(mainTabsProvider), isNot(contains(MainTab.listings)));
  });

  testWidgets('日程の変更: お休みの日を足すと closedDates だけ送り、listing_edited を記録', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [_event('e1', '朝市まつり')];
    final h = await _open(tester, repo);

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
      'closedDates': [formatYmd(_inDays(3))],
    });
    expect(h.logsOf('listing_edited').single['payload'], {'eventId': 'e1'});
    expect(find.text('日程を更新しました'), findsOneWidget);
  });

  testWidgets('日程の変更: 時間を「未定」にすると hours だけ送る。失敗はサーバーの文言を出す', (tester) async {
    const serverMessage = '開催期間を延ばす・別の日に移す変更は、「運営への連絡」から変更の申請をしてください';
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [_event('e1', '朝市まつり')]
      ..scheduleError = const ApiException(
        code: 'VALIDATION_ERROR',
        message: serverMessage,
        status: 400,
      );
    await _open(tester, repo);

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

  testWidgets('運営への連絡: 入力した項目だけ送る。空なら送らない。履歴を表示', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [_event('e1', '朝市まつり')]
      ..requests = [
        ListingRequest(
          requestId: 'req_0',
          eventId: 'e1',
          type: ListingRequestType.consult,
          status: 'answered',
          message: '駐車場について',
          createdAt: DateTime(2026, 12, 1),
          operatorNote: 'お電話でお伝えしました',
        ),
      ];
    await _open(tester, repo);

    await tester.tap(find.text('運営への連絡'));
    await tester.pumpAndSettle();
    expect(find.text('回答済み'), findsOneWidget);
    expect(find.text('運営から: お電話でお伝えしました'), findsOneWidget);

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
    expect(find.text('運営に送りました。返事は運営から電話でご連絡します'), findsOneWidget);
  });

  testWidgets('運営への連絡: 相談は本文が必須', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [_event('e1', '朝市まつり')];
    await _open(tester, repo);

    await tester.tap(find.text('運営への連絡'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('相談'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('送る'));
    await tester.pumpAndSettle();
    expect(find.text('相談の内容を入力してください'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, '相談の内容'),
      '期間を延ばしたいです',
    );
    await tester.tap(find.text('送る'));
    await tester.pumpAndSettle();
    expect(repo.createdRequests.single.draft.toJson(), {
      'type': 'consult',
      'message': '期間を延ばしたいです',
    });
  });

  testWidgets('取り下げ: 確認のあと withdraw を呼ぶ', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [_event('e1', '朝市まつり')];
    await _open(tester, repo);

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
      ..listings = [_event('e3', '終わった催し', expiresIn: -1, expired: true)];
    final h = await _open(tester, repo);

    await tester.tap(find.text('再申請'));
    await tester.pump();
    expect(h.container.read(resubmitSourceProvider)?.eventId, 'e3');
    expect(h.container.read(selectedTabProvider), MainTab.submit);
  });
}
