import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/core/storage/prefs_providers.dart';
import 'package:ehime_navi_app/features/settings/business_link_sheet.dart';
import 'package:ehime_navi_app/features/settings/settings_providers.dart';
import 'package:ehime_navi_app/features/settings/settings_screen.dart';
import 'package:ehime_navi_app/features/settings/user_attribute_screen.dart';
import 'package:ehime_navi_app/features/settings/widgets/business_link_tile.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  group('SettingsScreen', () {
    Future<TestHarness> create({
      Map<String, Object> prefs = const {},
      FakeBusinessRepository? business,
    }) {
      return TestHarness.create(
        prefsValues: prefs,
        overrides: [
          appVersionProvider.overrideWith((ref) async => '1.0.0+1'),
          businessRepositoryProvider.overrideWithValue(
            business ?? FakeBusinessRepository(),
          ),
          currentUserIdProvider.overrideWithValue('u1'),
        ],
      );
    }

    Future<void> openLinkSheet(WidgetTester tester, String code) async {
      await tester.tap(find.text('事業者の引き継ぎ'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), code);
      await tester.tap(find.text('登録'));
      await tester.pumpAndSettle();
    }

    testWidgets('項目の構成。個人情報・ポイント・通知の項目は無い', (tester) async {
      useTallScreen(tester);
      final h = await create();
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();

      for (final label in [
        'テーマ',
        'ニックネーム',
        '利用者属性',
        '事業者の引き継ぎ',
        'バージョン',
        'ライセンス',
        'プライバシーポリシー',
        'データをリセット',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('1.0.0+1'), findsOneWidget);
      expect(find.text('クラッシュログ'), findsOneWidget);
      for (final forbidden in ['ポイント', '通知', 'メール', '氏名', '電話']) {
        expect(find.textContaining(forbidden), findsNothing, reason: forbidden);
      }
      expect(h.logsOf('screen_view').single['payload'], {'screen': 'S-14'});
    });

    testWidgets('テーマとニックネームを変えられる', (tester) async {
      useTallScreen(tester);
      final h = await create();
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ダーク'));
      await tester.pumpAndSettle();
      expect(h.container.read(themeModeProvider), ThemeMode.dark);

      await tester.tap(find.text('ニックネーム'));
      await tester.pumpAndSettle();
      expect(find.textContaining('本名は入力しないでください'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'たろう');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(h.container.read(nicknameProvider), 'たろう');
    });

    testWidgets('引き継ぎ: 正規化して redeem → 掲載管理タブへ → business_linked → SnackBar', (tester) async {
      useTallScreen(tester);
      final business = FakeBusinessRepository();
      final h = await create(business: business);
      h.container.listen(mainTabsProvider, (_, _) {});
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text(BusinessLinkTile.linkedText), findsNothing);
      expect(h.container.read(mainTabsProvider), isNot(contains(MainTab.listings)));

      await openLinkSheet(tester, '  link-ab12-cd34 ');

      expect(business.redeemed, ['LINK-AB12-CD34']);
      expect(h.container.read(mainTabsProvider), contains(MainTab.listings));
      expect(h.container.read(selectedTabProvider), MainTab.listings);
      expect(find.text('掲載管理が使えるようになりました'), findsOneWidget);
      expect(find.byType(BusinessLinkSheet), findsNothing);
      expect(h.logsOf('business_linked'), hasLength(1));
      expect(find.text(BusinessLinkTile.linkedText), findsOneWidget);
    });

    testWidgets('引き継ぎ: 404 は「コードが見つからないか、期限が切れています」', (tester) async {
      useTallScreen(tester);
      final business = FakeBusinessRepository()
        ..redeemError = const ApiException(
          code: 'NOT_FOUND',
          message: '見つかりませんでした',
          status: 404,
        );
      final h = await create(business: business);
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();

      await openLinkSheet(tester, 'LINK-ZZZZ-ZZZZ');

      expect(find.text('コードが見つからないか、期限が切れています'), findsOneWidget);
      expect(h.container.read(selectedTabProvider), MainTab.home);
      expect(h.logsOf('business_linked'), isEmpty);
    });

    testWidgets('引き継ぎ: 429 はサーバーの文言。形式違いは API を呼ばない', (tester) async {
      useTallScreen(tester);
      const limited = '入力の失敗が続いたため、しばらくしてからお試しください';
      final business = FakeBusinessRepository()
        ..redeemError = const ApiException(
          code: 'RATE_LIMITED',
          message: limited,
          status: 429,
        );
      final h = await create(business: business);
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();

      await openLinkSheet(tester, 'LINK-AAAA-BBBB');
      expect(find.text(limited), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'hello');
      await tester.tap(find.text('登録'));
      await tester.pumpAndSettle();
      expect(business.redeemed, ['LINK-AAAA-BBBB']);
      expect(find.textContaining('コードの形式を確認してください'), findsOneWidget);
    });

    testWidgets('事業者の端末なら「この端末は事業者として登録されています」', (tester) async {
      useTallScreen(tester);
      final h = await create(business: FakeBusinessRepository(isBusiness: true));
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text(BusinessLinkTile.linkedText), findsOneWidget);
    });

    testWidgets('プライバシーポリシーはドラフトと明記する', (tester) async {
      useTallScreen(tester);
      final h = await create();
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('プライバシーポリシー'));
      await tester.pumpAndSettle();
      expect(find.text('ドラフト。公開前に法務確認が必要'), findsOneWidget);
    });

    testWidgets('データリセットは確認ダイアログを出す(キャンセルで何も消えない)', (tester) async {
      useTallScreen(tester);
      final h = await create(prefs: {'nickname': 'たろう'});
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('データをリセット'));
      await tester.pumpAndSettle();
      expect(find.text('データをリセットしますか?'), findsOneWidget);
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      expect(h.prefs.getString('nickname'), 'たろう');
      expect(h.container.read(nicknameProvider), 'たろう');
    });
  });

  group('UserAttributeScreen', () {
    Future<(TestHarness, FakeAttributeRepository)> create() async {
      final repo = FakeAttributeRepository();
      final h = await TestHarness.create(
        overrides: [attributeRepositoryProvider.overrideWithValue(repo)],
      );
      return (h, repo);
    }

    Widget launcher(TestHarness h) => h.app(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const UserAttributeScreen(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );

    testWidgets('目的の明示文があり、未入力では保存できない', (tester) async {
      useTallScreen(tester);
      final (h, repo) = await create();
      await tester.pumpWidget(launcher(h));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.text('アプリ改善と利用層の把握のために使います。入力は任意です。個人を特定する情報は取得しません'),
        findsOneWidget,
      );
      expect(h.logsOf('screen_view').single['payload'], {'screen': 'S-15'});
      final save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '保存'),
      );
      expect(save.onPressed, isNull);
      expect(repo.saved, isEmpty);
    });

    testWidgets('保存: API・端末に保存し attribute_set を記録、入力しないで閉じられる', (tester) async {
      useTallScreen(tester);
      final (h, repo) = await create();
      await tester.pumpWidget(launcher(h));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // 家族構成: 大人2・子ども1 → 年齢帯チップが出る。
      await tester.tap(find.text('大人の人数'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2人').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('子どもの人数'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1人').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('4〜6歳'));
      await tester.tap(find.text('年代'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30代').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('お住まいの市町'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('松山市').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('自然'));
      await tester.tap(find.text('グルメ'));
      await tester.pump();

      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      final saved = repo.saved.single;
      expect(saved.familyComposition!.adults, 2);
      expect(saved.familyComposition!.children, 1);
      expect(saved.familyComposition!.childAgeBands, ['4-6']);
      expect(saved.ageBand, '30s');
      expect(saved.municipality, 'matsuyama');
      expect(saved.interestCategories, ['nature', 'food']);
      expect(h.logsOf('attribute_set').single['payload'], {
        'ageBand': '30s',
        'municipality': 'matsuyama',
        'familyShape': 'a2c1',
        'interestCount': 2,
      });
      expect(h.prefs.getString('user_attribute'), contains('matsuyama'));
      expect(find.byType(UserAttributeScreen), findsNothing);

      // 再び開くと保存した値が入っている。
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('松山市'), findsOneWidget);
      await tester.tap(find.text('入力しない'));
      await tester.pumpAndSettle();
      expect(find.byType(UserAttributeScreen), findsNothing);
      expect(repo.saved, hasLength(1), reason: '「入力しない」では保存しない');
    });
  });
}
