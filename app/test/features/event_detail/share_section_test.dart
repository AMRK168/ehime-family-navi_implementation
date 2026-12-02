import 'package:ehime_navi_app/features/common/widgets/event_card.dart';
import 'package:ehime_navi_app/features/event_detail/widgets/share_section.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/harness.dart';

/// url_launcher の呼び出しを記録する。[opens] が false なら「開けなかった」を返す。
List<String> _mockUrlLauncher({bool opens = true}) {
  final launched = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          launched.add('${call.method}:${(call.arguments as Map)['url']}');
          return opens;
        },
      );
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          null,
        ),
  );
  return launched;
}

List<String> _mockClipboard() {
  final copied = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return copied;
}

const _event = Event(
  eventId: 'evt_share1',
  title: '秋のマルシェ',
  source: EventSource.userSubmitted,
);

Future<TestHarness> _pump(WidgetTester tester, Widget child) async {
  useTallScreen(tester);
  final h = await TestHarness.create();
  await tester.pumpWidget(
    h.app(Scaffold(body: SingleChildScrollView(child: child))),
  );
  await tester.pump();
  return h;
}

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  testWidgets('「LINEで共有」: LINEの共有画面を開く。リンクはこのイベントを指し、event_shared(line)を記録', (
    tester,
  ) async {
    final launched = _mockUrlLauncher();
    final h = await _pump(
      tester,
      const ShareSection(event: _event, via: 'recommend'),
    );

    await tester.tap(find.text('LINEで共有'));
    await tester.pump();
    await tester.pump();

    expect(launched, hasLength(1));
    // テスト環境の既定の OS は Android なので、スマホ向けの LINE 公式 URL スキームになる。
    final url = Uri.parse(launched.single.substring('launch:'.length));
    expect(url.host, 'line.me');
    expect(url.path, '/R/share');
    final message = url.queryParameters['text']!;
    expect(message, contains('秋のマルシェ'));
    expect(message, contains('#/event/evt_share1'));

    final logs = h.logsOf('event_shared');
    expect(logs, hasLength(1));
    expect(logs.single['payload'], {
      'eventId': 'evt_share1',
      'via': 'recommend',
      'target': 'line',
    });
    expect(find.text('LINEの共有画面を開けませんでした'), findsNothing);
  });

  testWidgets('LINEの共有画面を開けなければ案内を出す', (tester) async {
    _mockUrlLauncher(opens: false);
    await _pump(tester, const ShareSection(event: _event, via: 'direct'));
    await tester.tap(find.text('LINEで共有'));
    await tester.pump();
    await tester.pump();
    expect(find.text('LINEの共有画面を開けませんでした'), findsOneWidget);
  });

  testWidgets('「リンクをコピー」: 共有リンクをクリップボードへ。event_shared(copy)を記録', (
    tester,
  ) async {
    final copied = _mockClipboard();
    final h = await _pump(
      tester,
      const ShareSection(event: _event, via: 'direct'),
    );

    await tester.tap(find.text('リンクをコピー'));
    await tester.pump();

    expect(copied, hasLength(1));
    expect(Uri.parse(copied.single).fragment, '/event/evt_share1');
    expect(find.text('リンクをコピーしました'), findsOneWidget);
    expect(
      h.logsOf('event_shared').single['payload'],
      containsPair('target', 'copy'),
    );
  });

  testWidgets('QRは同じリンクを表す。「家族に共有」で表示/非表示', (tester) async {
    await _pump(tester, const ShareSection(event: _event, via: 'direct'));
    expect(find.text('共有用QRコード'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('共有用QRコード'), findsNothing);
  });

  testWidgets('一覧カード: おすすめの理由があれば表示し、無ければ表示しない', (tester) async {
    final h = await TestHarness.create();
    useTallScreen(tester);
    const withReasons = Event(
      eventId: 'e1',
      title: '離乳食講座',
      source: EventSource.userSubmitted,
      recommendReasons: ['お子さまの年齢に合いそう', 'お住まいの市町のイベント'],
    );
    const without = Event(
      eventId: 'e2',
      title: '講演会',
      source: EventSource.userSubmitted,
    );
    await tester.pumpWidget(
      h.app(
        const Scaffold(
          body: Column(
            children: [
              EventCard(event: withReasons, via: 'recommend'),
              EventCard(event: without, via: 'recommend'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('お子さまの年齢に合いそう / お住まいの市町のイベント'), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
  });

  test('Event: recommendReasons を JSON から読み、空なら出力しない', () {
    final e = Event.fromJson({
      'eventId': 'e',
      'title': 't',
      'source': 'user_submitted',
      'recommendReasons': ['興味のあるジャンル'],
    });
    expect(e.recommendReasons, ['興味のあるジャンル']);
    expect(e.toJson()['recommendReasons'], ['興味のあるジャンル']);
    final none = Event.fromJson({
      'eventId': 'e',
      'title': 't',
      'source': 'user_submitted',
    });
    expect(none.recommendReasons, isEmpty);
    expect(none.toJson().containsKey('recommendReasons'), isFalse);
  });
}
