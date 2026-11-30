import 'dart:async';

import 'package:ehime_navi_app/core/share/shared_link_providers.dart';
import 'package:ehime_navi_app/features/startup/startup_providers.dart';
import 'package:ehime_navi_app/features/startup/startup_screen.dart';
import 'package:ehime_navi_app/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/support/harness.dart';

/// アプリ全体の起動。画面が何も出ない(真っ白)事故を防ぐ。
/// 起動画面(StartupScreen)が表示されることだけを確かめる。通信はしない(起動処理を止めておく)。
void main() {
  testWidgets('起動すると起動画面が表示される', (tester) async {
    final h = await TestHarness.create(
      overrides: [startupProvider.overrideWith((ref) => Completer<void>().future)],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const EhimeNaviApp()),
    );
    await tester.pump();

    expect(find.byType(StartupScreen), findsOneWidget);
    expect(find.text('えひめファミリーナビ'), findsWidgets);
  });

  testWidgets('共有リンクで開かれても起動画面から始まる(リンクの行き先は保留される)', (tester) async {
    final h = await TestHarness.create(
      overrides: [
        startupProvider.overrideWith((ref) => Completer<void>().future),
        pendingSharedEventProvider.overrideWith(_Pending.new),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const EhimeNaviApp()),
    );
    await tester.pump();

    expect(find.byType(StartupScreen), findsOneWidget);
    expect(h.container.read(pendingSharedEventProvider), 'evt_shared', reason: '起動画面の段階では消費されない');
  });
}

class _Pending extends PendingSharedEventNotifier {
  @override
  String? build() => 'evt_shared';
}
