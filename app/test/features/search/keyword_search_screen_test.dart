import 'package:dio/dio.dart';
import 'package:ehime_navi_app/app/theme.dart';
import 'package:ehime_navi_app/core/analytics/analytics_service.dart';
import 'package:ehime_navi_app/core/storage/local_prefs.dart';
import 'package:ehime_navi_app/features/search/keyword_search_screen.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/paged.dart';
import 'package:ehime_navi_app/repositories/event_repository.dart';
import 'package:ehime_navi_app/repositories/log_repository.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Call {
  _Call(this.keyword, this.category, this.cursor);
  final String? keyword;
  final String? category;
  final String? cursor;
}

/// 1ページ目20件(続きあり) + 2ページ目5件。
class _FakeEvents extends EventRepository {
  _FakeEvents() : super(Dio());
  final List<_Call> calls = [];

  @override
  Future<Paged<Event>> search({
    String? keyword,
    String? category,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? bbox,
    EventSort sort = EventSort.startDate,
    int limit = 20,
    String? cursor,
  }) async {
    calls.add(_Call(keyword, category, cursor));
    final second = cursor != null;
    final count = second ? 5 : 20;
    final offset = second ? 20 : 0;
    return Paged(
      items: [
        for (var i = 0; i < count; i++)
          Event(
            eventId: 'e${offset + i}',
            title: 'イベント${offset + i}',
            source: EventSource.userSubmitted,
            startDate: DateTime.utc(2026, 11, 3),
          ),
      ],
      nextCursor: second ? null : 'c1',
      hasMore: !second,
    );
  }
}

void main() {
  setUpAll(() async => initializeDateFormatting('ja_JP'));

  testWidgets('末尾まで来ると次ページを取得して連結する / 入力は400msデバウンス / チップでカテゴリ指定', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = _FakeEvents();
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          eventRepositoryProvider.overrideWithValue(repo),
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
          home: const KeywordSearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.calls.length, 1);
    expect(find.text('イベント0'), findsOneWidget);

    // 末尾までスクロール → 2ページ目が取得される。
    await tester.scrollUntilVisible(
      find.text('イベント24'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('イベント24'), findsOneWidget);
    expect(repo.calls.where((c) => c.cursor == 'c1').length, 1);

    // 入力: 400ms 未満では検索しない。
    await tester.enterText(find.byType(TextField), '祭');
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.calls.any((c) => c.keyword == '祭'), isFalse);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(repo.calls.any((c) => c.keyword == '祭'), isTrue);

    // チップ: カテゴリ(祭り = festival)で絞り込む。
    await tester.tap(find.text('祭り'));
    await tester.pumpAndSettle();
    expect(repo.calls.last.category, 'festival');
    expect(tester.takeException(), isNull);
  });
}
