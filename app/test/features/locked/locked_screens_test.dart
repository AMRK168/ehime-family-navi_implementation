import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/features/locked/group_locked_screen.dart';
import 'package:ehime_navi_app/features/locked/instagram/instagram_post_providers.dart';
import 'package:ehime_navi_app/features/locked/localens_locked_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

/// url_launcher のチャネルを差し替え、呼ばれた URL を記録する。
/// [openable] に含まれるスキームだけ `canLaunch` / `launch` が成功する。
List<String> _mockUrlLauncher(Set<String> openable) {
  final calls = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          final url = (call.arguments as Map)['url'] as String;
          calls.add('${call.method}:$url');
          return openable.contains(Uri.parse(url).scheme);
        },
      );
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          null,
        ),
  );
  return calls;
}

void main() {
  testWidgets('グループ封鎖ページ: 表示時に locked_page_view、ボタンで alt_app_launch', (
    tester,
  ) async {
    final calls = _mockUrlLauncher({'https'});
    final h = await TestHarness.create();
    h.container.read(selectedTabProvider.notifier).select(MainTab.group);

    await tester.pumpWidget(h.app(const GroupLockedScreen()));
    await tester.pump();

    expect(find.text('グループ機能は準備中です'), findsOneWidget);
    expect(h.logsOf('locked_page_view'), hasLength(1));
    expect(h.logsOf('locked_page_view').single['payload'], {'page': 'group'});

    await tester.tap(find.text('LINEを開く'));
    await tester.pump();
    await tester.pump();

    final launches = h.logsOf('alt_app_launch');
    expect(launches, hasLength(1));
    expect(launches.single['payload'], {'target': 'line'});
    expect(calls, ['launch:https://line.me/R/nv/chat']);
    expect(find.text('アプリを開けませんでした'), findsNothing);
  });

  testWidgets('LINE を開けなければ案内を出す', (tester) async {
    final calls = _mockUrlLauncher({});
    final h = await TestHarness.create();

    await tester.pumpWidget(h.app(const GroupLockedScreen()));
    await tester.tap(find.text('LINEを開く'));
    await tester.pump();
    await tester.pump();

    expect(calls, ['launch:https://line.me/R/nv/chat']);
    expect(find.text('アプリを開けませんでした'), findsOneWidget);
  });

  testWidgets('LocaLens封鎖ページ: 非表示のタブでは locked_page_view を記録しない', (
    tester,
  ) async {
    final calls = _mockUrlLauncher({'https', 'instagram'});
    // 投稿に載せるイベントの候補は読み込めない状態でよい(イベントを載せずに開く操作を確かめる)。
    final h = await TestHarness.create(
      overrides: [
        instagramCandidatesProvider.overrideWith((ref) async => const []),
      ],
    );

    await tester.pumpWidget(h.app(const LocaLensLockedScreen()));
    await tester.pump();
    expect(find.text('みんなの体験(LocaLens)は準備中です'), findsOneWidget);
    expect(h.logsOf('locked_page_view'), isEmpty);

    h.container.read(selectedTabProvider.notifier).select(MainTab.localens);
    await tester.pump();
    await tester.pump();
    expect(h.logsOf('locked_page_view'), hasLength(1));
    expect(h.logsOf('locked_page_view').single['payload'], {
      'page': 'localens',
    });

    // ボタンで投稿文を用意する画面が出る。イベントを載せずに開くと、Instagram の投稿画面(テストの既定の OS は Android)。
    await tester.tap(find.text('Instagramに投稿する'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('イベントを載せずにInstagramを開く'));
    await tester.pump();
    await tester.pump();
    expect(h.logsOf('alt_app_launch').single['payload'], {
      'target': 'instagram',
      'withEvent': false,
    });
    expect(calls, ['launch:instagram://camera']);
  });
}
