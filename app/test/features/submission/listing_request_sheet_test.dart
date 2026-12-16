import 'package:ehime_navi_app/features/submission/listing_actions.dart';
import 'package:ehime_navi_app/features/submission/listing_request_sheet.dart';
import 'package:ehime_navi_app/features/submission/widgets/listing_tile.dart';
import 'package:ehime_navi_app/features/thread/thread_screen.dart';
import 'package:ehime_navi_app/features/thread/widgets/message_bubble.dart';
import 'package:ehime_navi_app/models/thread.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/fakes.dart';
import '../support/listings_harness.dart';

// 掲載管理の「変更の申請」シート(ListingRequestSheet)。

/// 掲載管理から「変更の申請」シートを開く。
Future<FakeBusinessRepository> _openSheet(WidgetTester tester) async {
  final repo = FakeBusinessRepository(isBusiness: true)
    ..listings = [listingEvent('e1', '朝市まつり')];
  await openMyListings(tester, repo);
  await tester.tap(find.text(ListingTile.contactLabel));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _send(WidgetTester tester) async {
  await tester.tap(find.text('送る'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  testWidgets('変更の申請: ホームページの URL を入れたら websiteUrl を送る。不正な URL は送らない', (
    tester,
  ) async {
    final repo = await _openSheet(tester);
    final field = find.widgetWithText(TextFormField, 'ホームページのURL');
    await tester.enterText(field, 'example.jp');
    await _send(tester);
    expect(find.text('http:// か https:// で始まるURLを入力してください'), findsOneWidget);
    expect(repo.createdRequests, isEmpty);

    await tester.enterText(field, 'https://example.jp/new');
    await _send(tester);
    expect(repo.createdRequests.single.draft.toJson(), {
      'type': 'change',
      'changes': {'websiteUrl': 'https://example.jp/new'},
    });
  });

  testWidgets('変更の申請:「ホームページの掲載をやめる」で websiteUrl: null を送る(入力欄は使わない)', (
    tester,
  ) async {
    final repo = await _openSheet(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'ホームページのURL'),
      'not a url',
    );
    await tester.tap(find.text('ホームページの掲載をやめる'));
    await tester.pump();
    await _send(tester);
    final changes =
        repo.createdRequests.single.draft.toJson()['changes'] as Map;
    expect(changes, {'websiteUrl': null});
    expect(changes.containsKey('websiteUrl'), isTrue);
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
    final threads = FakeThreadRepository(
      threads: [listingThread('sub_e1', 'e1')],
    );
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

  testWidgets('変更の申請:「運営とのやりとりを開く」でシートを閉じ、そのイベントのスレッドを開く', (tester) async {
    final repo = FakeBusinessRepository(isBusiness: true)
      ..listings = [listingEvent('e1', '朝市まつり')];
    final threads = FakeThreadRepository(
      threads: [listingThread('sub_e1', 'e1')],
    );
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
}
