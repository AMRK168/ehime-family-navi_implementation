import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../core/api/api_response.dart';
import '../core/util/date_codec.dart';
import '../models/event.dart';
import '../models/paged.dart';

/// `GET /events` の並び順。
enum EventSort {
  /// 開催日の昇順(既定)。
  startDate,

  /// 新着順。
  newest,
}

/// イベントAPI(api_contract 2.2 + requirements 6章2)。
class EventRepository {
  const EventRepository(this._dio);

  final Dio _dio;

  /// `bbox` 文字列(`minLng,minLat,maxLng,maxLat`)を作る。
  static String bboxOf(
    double minLng,
    double minLat,
    double maxLng,
    double maxLat,
  ) => '$minLng,$minLat,$maxLng,$maxLat';

  /// `GET /events`。`dateFrom/dateTo` 省略時、サーバーは終了済みイベントを除外する。
  /// `keyword` は空白区切りの AND。`bbox` は緯度経度なしのイベントを除外する。
  Future<Paged<Event>> search({
    String? keyword,
    String? category,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? bbox,
    EventSort sort = EventSort.startDate,
    int limit = 20,
    String? cursor,
  }) => guardApi(() async {
    final trimmed = keyword?.trim();
    final res = await _dio.get<dynamic>(
      '/events',
      queryParameters: {
        if (trimmed != null && trimmed.isNotEmpty) 'keyword': trimmed,
        if (category != null && category.isNotEmpty) 'category': category,
        if (dateFrom != null) 'dateFrom': formatYmd(dateFrom),
        if (dateTo != null) 'dateTo': formatYmd(dateTo),
        'bbox': ?bbox,
        'sort': sort.name,
        'limit': limit,
        'cursor': ?cursor,
      },
    );
    return res.toPaged(Event.fromJson);
  });

  /// `GET /events/{eventId}`。存在しなければ `404 NOT_FOUND`。
  Future<Event> getById(String eventId) => guardApi(() async {
    final res = await _dio.get<dynamic>('/events/$eventId');
    return Event.fromJson(res.dataMap);
  });

  /// `GET /events/recommend`。サーバー側ルールベースの推薦(個人情報は使わない)。
  Future<List<Event>> recommend({int limit = 10}) => guardApi(() async {
    final res = await _dio.get<dynamic>(
      '/events/recommend',
      queryParameters: {'limit': limit},
    );
    return res.dataList.map(Event.fromJson).toList();
  });
}
