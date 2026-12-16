import 'package:ehime_navi_app/features/event_detail/organizer_contact.dart';
import 'package:ehime_navi_app/features/event_detail/widgets/event_info_section.dart';
import 'package:ehime_navi_app/features/event_detail/widgets/external_launcher.dart';
import 'package:ehime_navi_app/features/event_detail/widgets/organizer_call_button.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/harness.dart';
import '../support/platform_mocks.dart';

const _phone = '089-000-0000';

Event _event({
  String source = EventSource.userSubmitted,
  String? phone = _phone,
  String? website,
}) => Event(
  eventId: 'e1',
  title: 'テストイベント',
  source: source,
  sourceUrl: source == EventSource.aiCollected ? 'https://example.jp/a' : null,
  contactPhone: phone,
  websiteUrl: website,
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

Map<String, dynamic> _contactPayload(TestHarness h) =>
    h.logsOf('organizer_contact').single['payload'] as Map<String, dynamic>;

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  test('「確認する」は電話番号があるときだけ', () {
    expect(OrganizerCallButton.isShownFor(_event()), isTrue);
    expect(OrganizerCallButton.isShownFor(_event(phone: null)), isFalse);
    expect(OrganizerCallButton.isShownFor(_event(phone: '  ')), isFalse);
  });

  testWidgets('「確認する」: 電話番号が無ければ出さない', (tester) async {
    await _pump(
      tester,
      OrganizerCallButton(event: _event(phone: null), via: 'keyword'),
    );
    expect(find.text(OrganizerCallButton.label), findsNothing);
    expect(find.byIcon(Icons.phone), findsNothing);
  });

  testWidgets('「確認する」: organizer_contact(phone) を記録して発信画面を開く', (tester) async {
    final launched = mockUrlLauncher();
    final h = await _pump(
      tester,
      OrganizerCallButton(event: _event(), via: 'keyword'),
    );
    expect(find.widgetWithIcon(OutlinedButton, Icons.phone), findsOneWidget);

    await tester.tap(find.text(OrganizerCallButton.label));
    await tester.pumpAndSettle();

    expect(launched, ['launch:tel:0890000000']);
    expect(_contactPayload(h), {
      'eventId': 'e1',
      'method': 'phone',
      'via': 'keyword',
    });
    expect(find.text(OrganizerContact.callDialogTitle), findsNothing);
    expect(
      find.text(OrganizerCallButton.aiPhoneNote),
      findsNothing,
      reason: '掲載のイベントには出さない',
    );
  });

  testWidgets('「確認する」: 発信画面を開けなければ番号とコピーのダイアログ', (tester) async {
    mockUrlLauncher(opens: false);
    final copied = mockClipboard();
    await _pump(tester, OrganizerCallButton(event: _event(), via: 'keyword'));

    await tester.tap(find.text(OrganizerCallButton.label));
    await tester.pumpAndSettle();
    expect(find.text(OrganizerContact.callDialogTitle), findsOneWidget);
    expect(find.text(_phone), findsOneWidget);
    expect(find.text('閉じる'), findsOneWidget);

    await tester.tap(find.text('番号をコピー'));
    await tester.pumpAndSettle();
    expect(copied, [_phone]);
    expect(find.text(OrganizerContact.callDialogTitle), findsNothing);
    expect(find.text('電話番号をコピーしました'), findsOneWidget);
  });

  testWidgets('「確認する」: パソコンのブラウザでは発信せず、最初からダイアログを出す', (tester) async {
    final launched = mockUrlLauncher();
    final h = await _pump(
      tester,
      OrganizerCallButton(event: _event(), via: 'map'),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.tap(find.text(OrganizerCallButton.label));
      await tester.pumpAndSettle();
      expect(launched, isEmpty);
      expect(find.text(OrganizerContact.callDialogTitle), findsOneWidget);
      await tester.tap(find.text('閉じる'));
      await tester.pumpAndSettle();
      expect(find.text(OrganizerContact.callDialogTitle), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    expect(_contactPayload(h), containsPair('method', 'phone'));
  });

  testWidgets('AI収集で電話番号があれば、AIが読み取った番号である注意を出す', (tester) async {
    await _pump(
      tester,
      OrganizerCallButton(
        event: _event(source: EventSource.aiCollected),
        via: 'keyword',
      ),
    );
    expect(find.text(OrganizerCallButton.label), findsOneWidget);
    expect(find.text(OrganizerCallButton.aiPhoneNote), findsOneWidget);
  });

  testWidgets('電話の行: 押すと organizer_contact(phone) を記録する', (tester) async {
    final launched = mockUrlLauncher();
    final h = await _pump(
      tester,
      EventInfoSection(event: _event(), via: 'date'),
    );
    await tester.tap(find.text(_phone));
    await tester.pumpAndSettle();
    expect(launched, ['launch:tel:0890000000']);
    expect(_contactPayload(h), {
      'eventId': 'e1',
      'method': 'phone',
      'via': 'date',
    });
  });

  testWidgets('ホームページの行: URL を短く出し、押すと開いて organizer_contact(website) を記録', (
    tester,
  ) async {
    const url = 'https://www.example.jp/shop/info/?ref=a';
    final launched = mockUrlLauncher();
    final h = await _pump(
      tester,
      EventInfoSection(
        event: _event(website: url),
        via: 'recommend',
      ),
    );
    expect(find.text('ホームページ'), findsOneWidget);
    expect(find.byIcon(Icons.language), findsOneWidget);
    expect(find.text('example.jp/shop/info'), findsOneWidget);

    await tester.tap(find.text('example.jp/shop/info'));
    await tester.pumpAndSettle();
    expect(launched, ['launch:$url']);
    expect(_contactPayload(h), {
      'eventId': 'e1',
      'method': 'website',
      'via': 'recommend',
    });
  });

  testWidgets('ホームページの行: URL が無ければ出さない', (tester) async {
    await _pump(tester, EventInfoSection(event: _event(), via: 'recommend'));
    expect(find.text('ホームページ'), findsNothing);
    expect(find.byIcon(Icons.language), findsNothing);
  });

  test('URL の短い表示: www・末尾の / ・クエリを省き、長ければ … で切る', () {
    expect(ExternalLauncher.shortLabelOf('https://example.jp/'), 'example.jp');
    expect(
      ExternalLauncher.shortLabelOf('http://www.example.jp/a/b/?q=1'),
      'example.jp/a/b',
    );
    final long = ExternalLauncher.shortLabelOf(
      'https://example.jp/${'a' * 60}',
    )!;
    expect(long.length, 40);
    expect(long.endsWith('…'), isTrue);
    expect(ExternalLauncher.shortLabelOf('ftp://example.jp'), isNull);
    expect(ExternalLauncher.shortLabelOf(null), isNull);
  });
}
