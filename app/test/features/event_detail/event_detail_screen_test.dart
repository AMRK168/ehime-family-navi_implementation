import 'package:dio/dio.dart';
import 'package:ehime_navi_app/app/theme.dart';
import 'package:ehime_navi_app/core/analytics/analytics_service.dart';
import 'package:ehime_navi_app/core/storage/local_prefs.dart';
import 'package:ehime_navi_app/core/util/recurrence_dates.dart';
import 'package:ehime_navi_app/features/common/format/date_format.dart';
import 'package:ehime_navi_app/features/common/format/recurrence_format.dart';
import 'package:ehime_navi_app/features/event_detail/event_detail_screen.dart';
import 'package:ehime_navi_app/features/event_detail/widgets/event_info_section.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:ehime_navi_app/models/price_band.dart';
import 'package:ehime_navi_app/models/reservation.dart';
import 'package:ehime_navi_app/models/visit.dart';
import 'package:ehime_navi_app/repositories/event_repository.dart';
import 'package:ehime_navi_app/repositories/log_repository.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:ehime_navi_app/repositories/reservation_repository.dart';
import 'package:ehime_navi_app/repositories/visit_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeEvents extends EventRepository {
  _FakeEvents(this.event) : super(Dio());
  final Event event;

  @override
  Future<Event> getById(String eventId) async => event;
}

class _FakeReservations extends ReservationRepository {
  _FakeReservations(this.items) : super(Dio());
  final List<Reservation> items;

  @override
  Future<List<Reservation>> list({String? month}) async => items;
}

class _FakeVisits extends VisitRepository {
  _FakeVisits() : super(Dio());
  final List<Visit> items = [];

  @override
  Future<List<Visit>> list() async => List.of(items);

  @override
  Future<Visit> create({required String eventId, required String via}) async {
    final v = Visit(visitId: 'v${items.length}', eventId: eventId);
    items.add(v);
    return v;
  }

  @override
  Future<void> remove(String visitId) async =>
      items.removeWhere((v) => v.visitId == visitId);
}

Future<void> _pump(
  WidgetTester tester,
  Event event, {
  List<Reservation> reservations = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        eventRepositoryProvider.overrideWithValue(_FakeEvents(event)),
        reservationRepositoryProvider.overrideWithValue(
          _FakeReservations(reservations),
        ),
        visitRepositoryProvider.overrideWithValue(_FakeVisits()),
        analyticsProvider.overrideWithValue(
          AnalyticsService(
            repository: LogRepository(Dio()),
            prefs: LocalPrefs(prefs),
            canSend: () => false,
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.build(brightness: Brightness.light),
        locale: const Locale('ja', 'JP'),
        supportedLocales: const [Locale('ja', 'JP')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: EventDetailScreen(
          eventId: event.eventId,
          via: 'keyword',
          initialEvent: event,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Event _event({
  required String source,
  String? sourceUrl,
  String? phone,
  List<String> missing = const [],
}) => Event(
  eventId: 'e1',
  title: 'テストイベント',
  source: source,
  sourceUrl: sourceUrl,
  contactPhone: phone,
  startDate: DateTime.now().add(const Duration(days: 3)),
  endDate: DateTime.now().add(const Duration(days: 4)),
  completeness: missing.isEmpty ? 'full' : 'partial',
  missingFields: missing,
);

Future<void> _scrollToBottom(WidgetTester tester) async {
  await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async => initializeDateFormatting('ja_JP'));

  testWidgets('AI収集: 注釈・情報元・公式ページボタンを常に出す(完全度に関係なく)', (tester) async {
    await _pump(
      tester,
      _event(
        source: EventSource.aiCollected,
        sourceUrl: 'https://example.jp/a/b',
      ),
    );
    await tester.scrollUntilVisible(find.text('公式ページを開く'), 200);
    expect(find.textContaining('AIが自動収集したもの'), findsOneWidget);
    expect(find.text('情報元: example.jp'), findsOneWidget);
    final button = find.widgetWithText(OutlinedButton, '公式ページを開く');
    expect(button, findsOneWidget);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI収集でURLが不正でもボタンは有効で、押すとエラーSnackBar', (tester) async {
    await _pump(
      tester,
      _event(source: EventSource.aiCollected, sourceUrl: 'not a url'),
    );
    await tester.scrollUntilVisible(find.text('公式ページを開く'), 200);
    final button = find.widgetWithText(OutlinedButton, '公式ページを開く');
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    // お出かけ前の注意書きが入って下に寄ったため、ボタン全体を画面内に入れてから押す。
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
    expect(find.textContaining('公式ページを開けませんでした'), findsOneWidget);
  });

  testWidgets('ユーザー掲載: 注釈と出典リンクは出さず、電話を出す', (tester) async {
    await _pump(
      tester,
      _event(source: EventSource.userSubmitted, phone: '089-000-0000'),
    );
    expect(find.textContaining('AIが自動収集'), findsNothing);
    expect(find.text('公式ページを開く'), findsNothing);
    expect(find.text('089-000-0000'), findsOneWidget);
    // 「予定に入れる」の下に「確認する」(電話)が出る。
    await tester.scrollUntilVisible(
      find.text('確認する'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.getTopLeft(find.text('確認する')).dy,
      greaterThan(tester.getTopLeft(find.text('予定に入れる')).dy),
    );
  });

  testWidgets('ユーザー掲載: 日程・時間・お休み・料金の行。時刻不明の案内は出さない', (tester) async {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day + 1);
    final closed = DateTime(today.year, today.month, today.day + 2);
    await _pump(
      tester,
      Event(
        eventId: 'e1',
        title: 'テストイベント',
        source: EventSource.userSubmitted,
        startDate: start,
        endDate: DateTime(today.year, today.month, today.day + 9),
        startHasTime: false,
        endHasTime: false,
        priceBand: PriceBand.upTo1000,
        hours: const EventHours.daily([
          TimeSlot(open: '10:00', close: '12:00'),
          TimeSlot(open: '13:00', close: '16:00'),
        ]),
        closedDates: [closed],
        hoursNote: '最終受付は15:30',
        contactPhone: '089-000-0000',
      ),
    );
    for (final label in ['日程', '時間', 'お休み', '料金', '電話']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('10:00〜12:00、13:00〜16:00'), findsOneWidget);
    expect(find.text('最終受付は15:30'), findsOneWidget);
    expect(find.text(DateFormat('M月d日(E)', 'ja_JP').format(closed)), findsOneWidget);
    expect(find.text('〜1,000円'), findsOneWidget);
    expect(find.text(EventInfoSection.priceNote), findsOneWidget);
    expect(find.text(EventInfoSection.unknownTimeNote), findsNothing);
    // 行の順: 日程 → 時間 → お休み → 料金 → 電話。
    final ys = [
      for (final label in ['日程', '時間', 'お休み', '料金', '電話'])
        tester.getTopLeft(find.text(label)).dy,
    ];
    expect([...ys]..sort(), ys);
  });

  testWidgets('隔週: 日程は「隔週土曜(期間)」と次回の開催日。予約が必要なら予約の行を料金の後に出す', (tester) async {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day + 1);
    final end = DateTime(today.year, today.month, today.day + 40);
    final key = EventHours.weekdayKeyOf(start);
    final recurrence = EventRecurrence.biweekly([key]);
    await _pump(
      tester,
      Event(
        eventId: 'e1',
        title: 'オープンキャンパス',
        source: EventSource.userSubmitted,
        startDate: start,
        endDate: end,
        startHasTime: false,
        endHasTime: false,
        priceBand: PriceBand.free,
        hours: const EventHours.daily([TimeSlot(open: '10:00', close: '12:00')]),
        recurrence: recurrence,
        openDates: expandOpenDates(start: start, end: end, recurrence: recurrence),
        reservationRequired: true,
      ),
    );
    final label = '隔週${EventHours.weekdayLabels[key]}曜';
    expect(find.text('$label(${formatEventPeriod(start, end, startHasTime: false, endHasTime: false)})'), findsOneWidget);
    expect(find.text('次回 ${formatOpenDay(start)}'), findsOneWidget);
    expect(find.text(EventInfoSection.reservationRequiredText), findsOneWidget);
    expect(find.text(EventInfoSection.reservationRequiredNote), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('予約')).dy,
      greaterThan(tester.getTopLeft(find.text('料金')).dy),
    );
  });

  testWidgets('日付を選ぶ(これからの開催日が6日以下): 日付を並べる。予約が不要なら「予約は不要です」', (tester) async {
    final today = DateTime.now();
    final a = DateTime(today.year, today.month, today.day + 2);
    final b = DateTime(today.year, today.month, today.day + 9);
    await _pump(
      tester,
      Event(
        eventId: 'e1',
        title: '体験会',
        source: EventSource.userSubmitted,
        startDate: DateTime(today.year, today.month, today.day + 1),
        endDate: DateTime(today.year, today.month, today.day + 20),
        startHasTime: false,
        endHasTime: false,
        recurrence: EventRecurrence.dates([a, b]),
        openDates: [a, b],
        reservationRequired: false,
      ),
    );
    expect(find.text('${formatOpenDay(a)}、${formatOpenDay(b)}'), findsOneWidget);
    expect(find.text(EventInfoSection.reservationNotRequiredText), findsOneWidget);
    expect(find.text(EventInfoSection.reservationRequiredNote), findsNothing);
  });

  testWidgets('AI収集(日付だけ・時間不明): 時刻不明の案内と「料金は主催者にご確認ください」', (tester) async {
    final today = DateTime.now();
    await _pump(
      tester,
      Event(
        eventId: 'e1',
        title: 'テストイベント',
        source: EventSource.aiCollected,
        sourceUrl: 'https://example.jp/a',
        startDate: DateTime(today.year, today.month, today.day + 3),
        startHasTime: false,
      ),
    );
    expect(find.text(EventInfoSection.unknownTimeNote), findsOneWidget);
    expect(find.text('時間'), findsNothing);
    expect(find.text('お休み'), findsNothing);
    expect(find.text(EventInfoSection.unknownPriceText), findsOneWidget);
    expect(find.text(EventInfoSection.priceNote), findsNothing);
    expect(find.text('予約'), findsNothing, reason: '予約の要否が不明なら出さない');
  });

  testWidgets('欠けた項目は「—」', (tester) async {
    await _pump(
      tester,
      _event(
        source: EventSource.userSubmitted,
        missing: ['locationName', 'description'],
      ),
    );
    // 場所・説明・カテゴリ(値なし)の3つ。
    expect(find.text('—'), findsNWidgets(3));
  });

  testWidgets('開催日なしは「予定に入れる」ボタン無効 + 理由', (tester) async {
    await _pump(
      tester,
      const Event(eventId: 'e1', title: 't', source: EventSource.userSubmitted),
    );
    // 一覧は遅延生成のため、「予定に入れる」ボタンが見える位置までスクロールする。
    await tester.scrollUntilVisible(
      find.text('予定に入れる'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    final button = find.widgetWithText(FilledButton, '予定に入れる');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(find.text('開催日が未定のため、予定に入れられません'), findsOneWidget);
  });

  testWidgets('予定に入れた日付を表示する', (tester) async {
    final date = DateTime.now().add(const Duration(days: 3));
    await _pump(
      tester,
      _event(source: EventSource.userSubmitted),
      reservations: [
        Reservation(
          reservationId: 'r1',
          eventId: 'e1',
          eventTitle: 't',
          reservedDate: DateTime(date.year, date.month, date.day),
          status: 'active',
        ),
      ],
    );
    await tester.scrollUntilVisible(
      find.textContaining('予定に入れています('),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('予定に入れています('), findsOneWidget);
  });

  testWidgets('行ってきた: 記録 → ✓表示 → 再タップで取消', (tester) async {
    await _pump(tester, _event(source: EventSource.userSubmitted));
    // 共有欄が下に付いて画面が長くなったので、下端ではなく対象のボタンが見える位置までスクロールする(一覧は遅延生成)。
    await tester.scrollUntilVisible(
      find.text('行ってきた'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('あなただけに表示される記録です'), findsOneWidget);
    await tester.tap(find.text('行ってきた'));
    await tester.pumpAndSettle();
    expect(find.text('行ってきた✓'), findsOneWidget);
    await tester.tap(find.text('行ってきた✓'));
    await tester.pumpAndSettle();
    expect(find.text('行ってきた'), findsOneWidget);
  });

  testWidgets('家族に共有: 既定ONでQR表示、OFFで消える', (tester) async {
    await _pump(tester, _event(source: EventSource.userSubmitted));
    await _scrollToBottom(tester);
    expect(find.text('共有用QRコード'), findsOneWidget);
    // 料金などの行が増えて画面が長くなったので、スイッチが画面内に入るまで寄せてから押す。
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('共有用QRコード'), findsNothing);
  });
}
