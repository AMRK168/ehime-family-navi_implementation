import 'package:dio/dio.dart';
import 'package:ehime_navi_app/app/main_navigation_providers.dart';
import 'package:ehime_navi_app/features/schedule/reservation_list_screen.dart';
import 'package:ehime_navi_app/features/schedule/schedule_providers.dart';
import 'package:ehime_navi_app/features/schedule/schedule_screen.dart';
import 'package:ehime_navi_app/features/schedule/widgets/reservation_tile.dart';
import 'package:flutter/material.dart';
import 'package:ehime_navi_app/models/reservation.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:ehime_navi_app/repositories/reservation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:table_calendar/table_calendar.dart';

import '../support/harness.dart';

class _FakeReservationRepository extends ReservationRepository {
  _FakeReservationRepository() : super(Dio());

  final List<String> cancelled = [];

  @override
  Future<ReservationReceipt> cancel(String reservationId) async {
    cancelled.add(reservationId);
    return ReservationReceipt(reservationId: reservationId, status: 'cancelled');
  }
}

Reservation _reservation(String id, String title, DateTime date) => Reservation(
  reservationId: id,
  eventId: 'evt_$id',
  eventTitle: title,
  reservedDate: date,
  status: 'active',
);

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));

  final today = DateTime.now();
  final todayDate = DateTime(today.year, today.month, today.day);
  final reservations = [
    _reservation('r1', '朝市まつり', todayDate),
    _reservation('r2', '親子工作教室', todayDate.add(const Duration(days: 1))),
  ];

  testWidgets('スケジュール: カレンダーと選択日の予定を表示し、表示時に schedule_opened を記録', (tester) async {
    useTallScreen(tester);
    final h = await TestHarness.create(
      overrides: [
        reservationsProvider.overrideWith((ref) async => reservations),
      ],
    );
    h.container.read(selectedTabProvider.notifier).select(MainTab.schedule);

    await tester.pumpWidget(h.app(const ScheduleScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(TableCalendar<Reservation>), findsOneWidget);
    expect(find.text('朝市まつり'), findsOneWidget);
    expect(find.text('親子工作教室'), findsNothing, reason: '選択日(今日)の予定だけ');
    expect(h.logsOf('schedule_opened'), hasLength(1));
    expect(h.logsOf('schedule_opened').single['payload'], {
      'reservationCount': 2,
    });
  });

  testWidgets('スケジュール: 予定が無い日は空表示', (tester) async {
    useTallScreen(tester);
    final h = await TestHarness.create(
      overrides: [reservationsProvider.overrideWith((ref) async => [])],
    );

    await tester.pumpWidget(h.app(const ScheduleScreen()));
    await tester.pumpAndSettle();

    expect(find.text('この日の予定はありません'), findsOneWidget);
  });

  testWidgets('予定の一覧: お休みになった日の予定に案内を出す', (tester) async {
    final h = await TestHarness.create(
      overrides: [
        reservationsProvider.overrideWith(
          (ref) async => [
            reservations.first,
            Reservation(
              reservationId: 'r3',
              eventId: 'evt_r3',
              eventTitle: '休みになった催し',
              reservedDate: todayDate.add(const Duration(days: 2)),
              status: 'active',
              dayClosed: true,
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(h.app(const ReservationListScreen()));
    await tester.pumpAndSettle();
    expect(find.text('休みになった催し'), findsOneWidget);
    expect(find.text(ReservationTile.dayClosedMessage), findsOneWidget, reason: '1件だけ');
    final text = tester.widget<Text>(find.text(ReservationTile.dayClosedMessage));
    expect(
      text.style?.color,
      Theme.of(tester.element(find.text('休みになった催し'))).colorScheme.error,
    );
  });

  testWidgets('予定の一覧: 中止・掲載の終了は、お休みより先にその案内を出す', (tester) async {
    Reservation r(String id, String title, String? notice) => Reservation(
      reservationId: id,
      eventId: 'evt_$id',
      eventTitle: title,
      reservedDate: todayDate.add(const Duration(days: 3)),
      status: 'active',
      dayClosed: notice != null,
      eventNotice: notice,
    );
    final h = await TestHarness.create(
      overrides: [
        reservationsProvider.overrideWith(
          (ref) async => [r('c1', '中止の催し', 'cancelled'), r('c2', '終わった催し', 'ended')],
        ),
      ],
    );

    await tester.pumpWidget(h.app(const ReservationListScreen()));
    await tester.pumpAndSettle();
    expect(find.text(ReservationTile.cancelledMessage), findsOneWidget);
    expect(find.text(ReservationTile.endedMessage), findsOneWidget);
    expect(find.text(ReservationTile.dayClosedMessage), findsNothing);
  });

  test('予定の JSON: eventNotice を読む(無ければ null)', () {
    final base = {'reservationId': 'r', 'eventId': 'e', 'eventTitle': 't', 'reservedDate': '2026-12-20', 'status': 'active'};
    expect(Reservation.fromJson({...base, 'eventNotice': 'cancelled'}).eventNotice, 'cancelled');
    expect(Reservation.fromJson(base).eventNotice, isNull);
  });

  testWidgets('予定の一覧: 「予定から外す」の確認 → cancel → reservation_cancelled', (tester) async {
    final fake = _FakeReservationRepository();
    final h = await TestHarness.create(
      overrides: [
        reservationsProvider.overrideWith((ref) async => reservations),
        reservationRepositoryProvider.overrideWithValue(fake),
      ],
    );

    await tester.pumpWidget(h.app(const ReservationListScreen()));
    await tester.pumpAndSettle();
    expect(find.text('朝市まつり'), findsOneWidget);
    expect(find.text('親子工作教室'), findsOneWidget);
    expect(h.logsOf('screen_view').single['payload'], {'screen': 'S-08'});

    await tester.tap(find.text('予定から外す').first);
    await tester.pumpAndSettle();
    expect(find.text('予定から外しますか?'), findsOneWidget);

    // 「戻る」では何も起きない。
    await tester.tap(find.text('戻る'));
    await tester.pumpAndSettle();
    expect(fake.cancelled, isEmpty);

    await tester.tap(find.text('予定から外す').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('外す'));
    await tester.pumpAndSettle();

    expect(fake.cancelled, ['r1']);
    expect(h.logsOf('reservation_cancelled').single['payload'], {
      'eventId': 'evt_r1',
    });
  });
}
