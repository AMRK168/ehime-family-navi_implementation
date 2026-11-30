import 'package:dio/dio.dart';
import 'package:ehime_navi_app/app/theme.dart';
import 'package:ehime_navi_app/core/analytics/analytics_service.dart';
import 'package:ehime_navi_app/core/storage/local_prefs.dart';
import 'package:ehime_navi_app/features/home/home_screen.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/repositories/event_repository.dart';
import 'package:ehime_navi_app/repositories/log_repository.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeEventRepository extends EventRepository {
  _FakeEventRepository() : super(Dio());

  @override
  Future<List<Event>> recommend({int limit = 10}) async => [
    for (var i = 0; i < 3; i++)
      Event(
        eventId: 'e$i',
        title: 'とても長いタイトルのイベントです。二行を超えても表示が崩れないことを確認します $i',
        source: i == 0 ? EventSource.aiCollected : EventSource.userSubmitted,
        locationName: '松山市の長い名前の会場',
        startDate: DateTime.utc(2026, 11, 3, 0),
      ),
  ];
}

Future<void> _pumpHome(
  WidgetTester tester, {
  required Size size,
  required double textScale,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        eventRepositoryProvider.overrideWithValue(_FakeEventRepository()),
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: HomeScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async => initializeDateFormatting('ja_JP'));

  for (final (name, size, scale) in [
    ('標準', const Size(360, 640), 1.0),
    ('小さい画面 + 文字1.5倍', const Size(320, 480), 1.5),
    ('文字2倍', const Size(360, 640), 2.0),
  ]) {
    testWidgets('ホーム: $name でオーバーフローしない', (tester) async {
      await _pumpHome(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.text('オススメ新着'), findsOneWidget);
      expect(find.text('キーワード'), findsOneWidget);
      // 下までスクロールしても例外が出ない。
      await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('えひめファミリーナビの使い方'), findsOneWidget);
    });
  }
}
