import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/features/common/widgets/tab_shown_listener.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('自分のタブが選ばれた切り替えのときだけ onShown を呼ぶ', (tester) async {
    var shown = 0;
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final selected = ref.watch(selectedTabProvider);
                final tabs = [MainTab.home, MainTab.schedule];
                return IndexedStack(
                  index: tabs.indexOf(selected).clamp(0, 1),
                  children: [
                    const Text('home'),
                    TabShownListener(
                      tab: MainTab.schedule,
                      onShown: () => shown++,
                      child: Builder(
                        builder: (context) => ElevatedButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                body: ElevatedButton(
                                  onPressed: () =>
                                      Navigator.of(context).pop(),
                                  child: const Text('back'),
                                ),
                              ),
                            ),
                          ),
                          child: const Text('push'),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(shown, 0, reason: '非表示のタブでは呼ばない');

    container.read(selectedTabProvider.notifier).select(MainTab.schedule);
    await tester.pumpAndSettle();
    expect(shown, 1, reason: 'タブが表示されたとき1回');

    container.read(selectedTabProvider.notifier).select(MainTab.schedule);
    await tester.pumpAndSettle();
    expect(shown, 1, reason: '同じタブの再選択では呼ばない');

    await tester.tap(find.text('push'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('back'));
    await tester.pumpAndSettle();
    expect(shown, 1, reason: '別ルートから戻っただけでは呼ばない');

    container.read(selectedTabProvider.notifier).select(MainTab.home);
    await tester.pumpAndSettle();
    container.read(selectedTabProvider.notifier).select(MainTab.schedule);
    await tester.pumpAndSettle();
    expect(shown, 2, reason: '切り替えて再表示したら呼ぶ');
  });

  testWidgets('最初から選ばれているタブでは初回に1回呼ぶ', (tester) async {
    var shown = 0;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(selectedTabProvider.notifier).select(MainTab.schedule);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: TabShownListener(
            tab: MainTab.schedule,
            onShown: () => shown++,
            child: const Text('x'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(shown, 1);
  });
}
