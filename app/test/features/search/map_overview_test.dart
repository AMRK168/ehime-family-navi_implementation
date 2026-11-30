import 'package:dio/dio.dart';
import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/features/search/search_providers.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/paged.dart';
import 'package:ehime_navi_app/repositories/event_repository.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeEvents extends EventRepository {
  _FakeEvents({this.failOnSecond = false}) : super(Dio());
  final bool failOnSecond;
  final List<String?> bboxes = [];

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
    bboxes.add(bbox);
    if (cursor != null && failOnSecond) {
      throw const ApiException(code: 'SERVER_ERROR', message: '失敗', status: 500);
    }
    final second = cursor != null;
    return Paged(
      items: [
        Event(
          eventId: second ? 'b' : 'a',
          title: second ? '2件目' : '1件目',
          source: EventSource.aiCollected,
          startDate: DateTime.utc(2026, 11, 20),
          latitude: 33.84,
          longitude: 132.77,
        ),
        // 緯度経度が無いものはピンにしない。
        Event(
          eventId: second ? 'd' : 'c',
          title: '場所不明',
          source: EventSource.aiCollected,
          startDate: DateTime.utc(2026, 11, 20),
        ),
      ],
      nextCursor: second ? null : 'c1',
      hasMore: !second,
    );
  }
}

void main() {
  test('地図の初期ピン: 愛媛県全体を範囲に全ページ分集め、緯度経度の無いものは除く', () async {
    final repo = _FakeEvents();
    final container = ProviderContainer(
      overrides: [eventRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final events = await container.read(mapOverviewProvider.future);
    expect(events.map((e) => e.eventId), ['a', 'b']);
    expect(repo.bboxes.toSet().single, isNotNull);
  });

  test('地図の初期ピン: 途中のページで失敗しても、取れた分は出す', () async {
    final container = ProviderContainer(
      overrides: [
        eventRepositoryProvider.overrideWithValue(
          _FakeEvents(failOnSecond: true),
        ),
      ],
    );
    addTearDown(container.dispose);
    final events = await container.read(mapOverviewProvider.future);
    expect(events.map((e) => e.eventId), ['a']);
  });
}
