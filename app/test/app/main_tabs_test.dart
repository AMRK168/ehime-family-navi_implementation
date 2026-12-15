import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/core/session/business_providers.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/support/fakes.dart';
import '../features/support/harness.dart';

/// 「掲載管理」タブは GET /me/business が true のときだけ出る(ゲスト ID で判定。コードは持たない)。
void main() {
  Future<(TestHarness, FakeBusinessRepository)> setup({
    bool isBusiness = false,
  }) async {
    final repo = FakeBusinessRepository(isBusiness: isBusiness);
    final h = await TestHarness.create(
      overrides: [businessRepositoryProvider.overrideWithValue(repo)],
    );
    h.container.listen(mainTabsProvider, (_, _) {});
    return (h, repo);
  }

  Future<List<MainTab>> tabsFor(TestHarness h, String userId) async {
    h.container.read(authStateProvider.notifier).userIdChanged(userId);
    await h.container.read(isBusinessProvider.future);
    return h.container.read(mainTabsProvider);
  }

  test('事業者なら掲載管理タブが出る', () async {
    final (h, _) = await setup(isBusiness: true);
    expect(await tabsFor(h, 'u1'), contains(MainTab.listings));
  });

  test('事業者でなければ出ない', () async {
    final (h, _) = await setup();
    expect(await tabsFor(h, 'u1'), isNot(contains(MainTab.listings)));
  });

  test('ゲストが無い間は問い合わせず false', () async {
    final (h, repo) = await setup(isBusiness: true);
    expect(await h.container.read(isBusinessProvider.future), isFalse);
    expect(repo.meCalls, 0);
  });

  test('取得に失敗したら false(タブを出さない)', () async {
    final (h, repo) = await setup(isBusiness: true);
    repo.meError = const ApiException(code: 'NETWORK', message: 'x');
    expect(await tabsFor(h, 'u1'), isNot(contains(MainTab.listings)));
  });

  test('ゲストが変わると取り直す', () async {
    final (h, repo) = await setup(isBusiness: true);
    expect(await tabsFor(h, 'u1'), contains(MainTab.listings));
    repo.isBusiness = false;
    expect(await tabsFor(h, 'u2'), isNot(contains(MainTab.listings)));
    expect(repo.meCalls, 2);
  });
}
