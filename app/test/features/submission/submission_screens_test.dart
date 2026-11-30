import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/core/storage/prefs_providers.dart';
import 'package:ehime_navi_app/features/submission/code_register_sheet.dart';
import 'package:ehime_navi_app/features/submission/event_submit_screen.dart';
import 'package:ehime_navi_app/features/submission/my_listings_screen.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

const _phone = '089-123-4567';

Event _event(String id, String title, {DateTime? deadline, String? status}) =>
    Event(
      eventId: id,
      title: title,
      source: EventSource.userSubmitted,
      locationName: '松山城',
      description: '説明',
      startDate: DateTime.now().add(const Duration(days: 3)),
      displayDeadline: deadline,
      submissionStatus: status,
    );

void main() {
  group('EventSubmitScreen', () {
    testWidgets('未入力・掲載可否の未選択では送信できない。submission_started は1回', (tester) async {
      useTallScreen(tester);
      final repo = FakeSubmissionRepository();
      final h = await TestHarness.create(
        overrides: [submissionRepositoryProvider.overrideWithValue(repo)],
      );
      h.container.read(selectedTabProvider.notifier).select(MainTab.submit);

      await tester.pumpWidget(h.app(const EventSubmitScreen()));
      await tester.pump();
      expect(
        find.text('イベント掲載には運営の確認が必要です。申請後、運営からご連絡のうえ掲載します'),
        findsOneWidget,
      );
      expect(h.logsOf('submission_started'), hasLength(1));

      await tester.tap(find.text('申請する'));
      await tester.pump();
      expect(find.text('イベント名を入力してください'), findsOneWidget);
      expect(find.text('開始日時を選んでください'), findsOneWidget);
      expect(find.text('掲載の可否を選んでください'), findsOneWidget);
      expect(find.text('連絡先の電話番号を入力してください'), findsOneWidget);
      expect(repo.calls, isEmpty);
    });

    testWidgets('入力 → 申請 → 完了表示。電話番号は端末にもログにも残らない', (tester) async {
      useTallScreen(tester);
      final repo = FakeSubmissionRepository();
      final h = await TestHarness.create(
        overrides: [submissionRepositoryProvider.overrideWithValue(repo)],
      );
      h.container.read(selectedTabProvider.notifier).select(MainTab.submit);
      await tester.pumpWidget(h.app(const EventSubmitScreen()));
      await tester.pump();

      Future<void> type(String label, String text) async {
        await tester.enterText(
          find.widgetWithText(TextFormField, label),
          text,
        );
      }

      await type('イベント名', '朝市まつり');
      await type('場所', '松山城');
      await type('説明(短文)', '地元の朝市です');
      await type('連絡先の電話番号(必須)', _phone);
      // 開始日時: 日付 → 時刻の順に選ぶ。
      await tester.tap(find.text('開始日時'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('掲載しない(運営連絡用のみ)'));
      await tester.pump();

      await tester.tap(find.text('申請する'));
      await tester.pumpAndSettle();

      expect(find.text('申請を受け付けました'), findsOneWidget);
      expect(find.text('運営からご連絡のうえ掲載します'), findsOneWidget);
      final sent = repo.submitted!;
      expect(sent.eventDraft.title, '朝市まつり');
      expect(sent.eventDraft.locationName, '松山城');
      expect(sent.applicantContact, _phone);
      expect(sent.phonePublishAllowed, isFalse);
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
  });

  group('CodeRegisterSheet', () {
    Future<TestHarness> open(
      WidgetTester tester,
      FakeListerRepository repo,
    ) async {
      final h = await TestHarness.create(
        overrides: [listerRepositoryProvider.overrideWithValue(repo)],
      );
      await tester.pumpWidget(
        h.app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => CodeRegisterSheet.show(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('成功: 正規化して検証 → 保存 → 掲載管理タブへ → SnackBar', (tester) async {
      final repo = FakeListerRepository();
      final h = await open(tester, repo);
      expect(h.logsOf('screen_view').single['payload'], {'screen': 'S-10'});

      await tester.enterText(find.byType(TextField), '  lister-ab12-cd34 ');
      await tester.tap(find.text('登録'));
      await tester.pumpAndSettle();

      expect(repo.verified, ['LISTER-AB12-CD34']);
      expect(h.container.read(listerCodeProvider), 'LISTER-AB12-CD34');
      expect(h.container.read(selectedTabProvider), MainTab.listings);
      expect(h.container.read(mainTabsProvider), contains(MainTab.listings));
      expect(find.text('掲載管理が使えるようになりました'), findsOneWidget);
      expect(find.byType(CodeRegisterSheet), findsNothing);
      expect(h.logsOf('lister_code_registered'), hasLength(1));
    });

    testWidgets('無効コード(NOT_FOUND)は「コードが見つかりません」', (tester) async {
      final repo = FakeListerRepository()
        ..verifyError = const ApiException(
          code: 'NOT_FOUND',
          message: '見つかりませんでした',
          status: 404,
        );
      final h = await open(tester, repo);

      await tester.enterText(find.byType(TextField), 'LISTER-ZZZZ-ZZZZ');
      await tester.tap(find.text('登録'));
      await tester.pumpAndSettle();

      expect(find.text('コードが見つかりません'), findsOneWidget);
      expect(h.container.read(listerCodeProvider), isNull);
      expect(h.logsOf('lister_code_registered'), isEmpty);
    });

    testWidgets('形式が違えば API を呼ばない', (tester) async {
      final repo = FakeListerRepository();
      await open(tester, repo);

      await tester.enterText(find.byType(TextField), 'hello');
      await tester.tap(find.text('登録'));
      await tester.pumpAndSettle();

      expect(repo.verified, isEmpty);
      expect(find.textContaining('コードの形式を確認してください'), findsOneWidget);
    });
  });

  group('MyListingsScreen', () {
    const prefsWithCode = <String, Object>{'lister_code': 'LISTER-AB12-CD34'};

    testWidgets('掲載中 / 掲載期限切れを表示する', (tester) async {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final repo = FakeListerRepository()
        ..listings = [
          _event('e1', '朝市まつり', status: 'published'),
          _event('e2', '終わった催し', deadline: yesterday, status: 'published'),
        ];
      final h = await TestHarness.create(
        prefsValues: prefsWithCode,
        overrides: [listerRepositoryProvider.overrideWithValue(repo)],
      );

      await tester.pumpWidget(h.app(const MyListingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('朝市まつり'), findsOneWidget);
      expect(find.text('終わった催し'), findsOneWidget);
      expect(find.text('掲載中'), findsOneWidget);
      expect(find.text('掲載期限切れ'), findsOneWidget);
    });

    testWidgets('FORBIDDEN ならコードを消して「コードが無効になりました」', (tester) async {
      final repo = FakeListerRepository()
        ..listingsError = const ApiException(
          code: 'FORBIDDEN',
          message: 'この操作はできません',
          status: 403,
        );
      final h = await TestHarness.create(
        prefsValues: prefsWithCode,
        overrides: [listerRepositoryProvider.overrideWithValue(repo)],
      );

      await tester.pumpWidget(h.app(const MyListingsScreen()));
      await tester.pumpAndSettle();

      expect(h.container.read(listerCodeProvider), isNull);
      expect(h.prefs.getString('lister_code'), isNull);
      expect(find.text('コードが無効になりました'), findsOneWidget);
      expect(h.container.read(mainTabsProvider), isNot(contains(MainTab.listings)));
    });

    testWidgets('編集: 変更した項目だけ送り、listing_edited を記録する', (tester) async {
      useTallScreen(tester);
      final repo = FakeListerRepository()
        ..listings = [_event('e1', '朝市まつり', status: 'published')];
      final h = await TestHarness.create(
        prefsValues: prefsWithCode,
        overrides: [listerRepositoryProvider.overrideWithValue(repo)],
      );
      await tester.pumpWidget(h.app(const MyListingsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'イベント名'),
        '朝市まつり2026',
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(repo.updates, hasLength(1));
      expect(repo.updates.single.eventId, 'e1');
      expect(repo.updates.single.code, 'LISTER-AB12-CD34');
      expect(repo.updates.single.patch.toJson(), {'title': '朝市まつり2026'});
      expect(h.logsOf('listing_edited').single['payload'], {'eventId': 'e1'});
      expect(find.text('掲載内容を更新しました'), findsOneWidget);
    });
  });
}
