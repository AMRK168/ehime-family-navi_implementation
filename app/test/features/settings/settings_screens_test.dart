import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/core/storage/prefs_providers.dart';
import 'package:ehime_navi_app/features/settings/settings_providers.dart';
import 'package:ehime_navi_app/features/settings/settings_screen.dart';
import 'package:ehime_navi_app/features/settings/user_attribute_screen.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  group('SettingsScreen', () {
    Future<TestHarness> create({Map<String, Object> prefs = const {}}) {
      return TestHarness.create(
        prefsValues: prefs,
        overrides: [appVersionProvider.overrideWith((ref) async => '1.0.0+1')],
      );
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
        '掲載者コードを登録',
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

    testWidgets('掲載者コードは確認ダイアログのあと削除できる', (tester) async {
      useTallScreen(tester);
      final h = await create(prefs: {'lister_code': 'LISTER-AB12-CD34'});
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('LISTER-AB12-CD34'), findsNothing, reason: '全体は表示しない');

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      expect(h.container.read(listerCodeProvider), isNotNull);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('削除する'));
      await tester.pumpAndSettle();
      expect(h.container.read(listerCodeProvider), isNull);
      expect(h.container.read(mainTabsProvider), isNot(contains(MainTab.listings)));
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
      final h = await create(prefs: {'lister_code': 'LISTER-AB12-CD34'});
      await tester.pumpWidget(h.app(const SettingsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('データをリセット'));
      await tester.pumpAndSettle();
      expect(find.text('データをリセットしますか?'), findsOneWidget);
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      expect(h.container.read(listerCodeProvider), isNotNull);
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
