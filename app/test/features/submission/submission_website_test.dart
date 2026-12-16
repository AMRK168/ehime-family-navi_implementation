import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/price_band.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/submit_harness.dart';

const _label = 'ホームページのURL(任意)';
const _badUrlMessage = 'http:// か https:// で始まるURLを入力してください';

/// 必須の項目を入れる(ホームページは入れない)。
Future<void> _fillRequired(WidgetTester tester) async {
  await typeInto(tester, 'イベント名', '朝市まつり');
  await typeInto(tester, '場所', '松山城');
  await typeInto(tester, '説明(短文)', '地元の朝市です');
  await typeInto(tester, '連絡先の電話番号(必須)', kTestPhone);
  await pickStartToday(tester);
  await tester.tap(find.text('体験無料'));
  await tester.tap(find.text('不要(当日そのまま参加できる)'));
  await tester.tap(find.text('掲載しない(運営連絡用のみ)'));
  await tester.pump();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.text('申請する'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  testWidgets('ホームページの欄: 任意・URL用キーボード・500字まで。説明の後、画像の前に置く', (tester) async {
    await openSubmitScreen(tester);
    expect(find.text('お持ちの場合だけ入力してください。空欄のままで申請できます'), findsOneWidget);
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.widgetWithText(TextFormField, _label),
        matching: find.byType(TextField),
      ),
    );
    expect(field.maxLength, 500);
    expect(field.keyboardType, TextInputType.url);
    double y(Finder f) => tester.getTopLeft(f).dy;
    expect(y(find.text(_label)), greaterThan(y(find.text('説明(短文)'))));
    expect(y(find.text(_label)), lessThan(y(find.text('画像(任意)'))));
  });

  testWidgets('ホームページが空欄なら websiteUrl を送らない', (tester) async {
    final (_, repo) = await openSubmitScreen(tester);
    await _fillRequired(tester);
    await _submit(tester);
    expect(repo.submitted, isNotNull);
    expect(
      repo.submitted!.eventDraft.toJson().containsKey('websiteUrl'),
      isFalse,
    );
  });

  testWidgets('ホームページを入れたら websiteUrl を送る', (tester) async {
    final (_, repo) = await openSubmitScreen(tester);
    await _fillRequired(tester);
    await typeInto(tester, _label, ' https://example.jp/shop ');
    await _submit(tester);
    expect(
      repo.submitted!.eventDraft.toJson()['websiteUrl'],
      'https://example.jp/shop',
    );
  });

  testWidgets('http/https 以外の URL は送らずに案内を出す', (tester) async {
    final (_, repo) = await openSubmitScreen(tester);
    await _fillRequired(tester);
    for (final bad in ['example.jp', 'ftp://example.jp', 'https://']) {
      await typeInto(tester, _label, bad);
      await _submit(tester);
      expect(find.text(_badUrlMessage), findsOneWidget, reason: bad);
    }
    expect(repo.calls, isEmpty);
  });

  testWidgets('再申請: ホームページもコピーして送る', (tester) async {
    const previous = Event(
      eventId: 'evt_old',
      title: '朝市まつり',
      source: EventSource.userSubmitted,
      locationName: '松山城',
      description: '地元の朝市です',
      priceBand: PriceBand.free,
      reservationRequired: false,
      websiteUrl: 'https://example.jp/old',
    );
    final (_, repo) = await openSubmitScreen(tester, resubmit: previous);
    final field = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, _label),
    );
    expect(field.controller!.text, 'https://example.jp/old');

    await typeInto(tester, '連絡先の電話番号(必須)', kTestPhone);
    await pickStartToday(tester);
    await tester.tap(find.text('掲載しない(運営連絡用のみ)'));
    await tester.pump();
    await _submit(tester);
    expect(
      repo.submitted!.eventDraft.toJson()['websiteUrl'],
      'https://example.jp/old',
    );
  });
}
