import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../core/session/session_providers.dart';
import '../../models/event.dart';
import '../../models/paged.dart';
import '../../repositories/event_repository.dart';
import '../../repositories/repository_providers.dart';
import 'polygon_utils.dart';

/// 検索結果1ページの件数。
const int kSearchPageSize = 20;

/// `search_performed` の `method` の値(measurement_spec 2.1)。
abstract final class SearchMethods {
  static const String keyword = 'keyword';
  static const String map = 'map';
  static const String date = 'date';
  static const String recommend = 'recommend';
}

/// サーバーに投げる検索条件。Provider の family キーなので `==` を実装している。
/// 絞り込みはすべてサーバー側(`EventRepository.search`)で行う。
@immutable
class SearchQuery {
  const SearchQuery({
    this.keyword,
    this.category,
    this.dateFrom,
    this.dateTo,
    this.logMethod,
  });

  final String? keyword;
  final String? category;
  final DateTime? dateFrom;
  final DateTime? dateTo;

  /// 非 null のとき、取得成功で `search_performed` をこの method で記録する。
  /// 画面を開いただけの初期表示は記録しないため null にする。
  final String? logMethod;

  @override
  bool operator ==(Object other) =>
      other is SearchQuery &&
      other.keyword == keyword &&
      other.category == category &&
      other.dateFrom == dateFrom &&
      other.dateTo == dateTo &&
      other.logMethod == logMethod;

  @override
  int get hashCode =>
      Object.hash(keyword, category, dateFrom, dateTo, logMethod);
}

/// ページング済みの検索結果と、追加読み込みの状態。
@immutable
class SearchResults {
  const SearchResults({
    required this.paged,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final Paged<Event> paged;
  final bool loadingMore;

  /// 追加ページの取得に失敗したときのメッセージ。一覧は残したまま末尾に再試行を出す。
  final String? loadMoreError;

  List<Event> get items => paged.items;
  bool get hasMore => paged.hasMore;
}

/// 検索結果(1ページ目 + 末尾での追加読み込み)。
class SearchResultsNotifier
    extends AutoDisposeFamilyAsyncNotifier<SearchResults, SearchQuery> {
  bool _disposed = false;

  Future<Paged<Event>> _fetch({String? cursor}) => ref
      .read(eventRepositoryProvider)
      .search(
        keyword: arg.keyword,
        category: arg.category,
        dateFrom: arg.dateFrom,
        dateTo: arg.dateTo,
        limit: kSearchPageSize,
        cursor: cursor,
      );

  @override
  Future<SearchResults> build(SearchQuery arg) async {
    ref.onDispose(() => _disposed = true);
    // ゲストが再発行されたら取り直す。
    ref.watch(currentUserIdProvider);
    final paged = await _fetch();
    final method = arg.logMethod;
    if (method != null && !_disposed) {
      ref.read(analyticsProvider).log(AnalyticsEvents.searchPerformed, {
        AnalyticsKeys.method: method,
        AnalyticsKeys.hasKeyword: arg.keyword != null,
        // サーバーは総件数を返さないため、1ページ目の件数(hasMore なら下限値)。
        AnalyticsKeys.resultCount: paged.items.length,
      });
    }
    return SearchResults(paged: paged);
  }

  /// 次のページを取得して末尾に連結する。取得中・最終ページでは何もしない。
  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final cursor = current?.paged.nextCursor;
    if (current == null || !current.hasMore || current.loadingMore) return;
    if (cursor == null) return;
    state = AsyncData(SearchResults(paged: current.paged, loadingMore: true));
    try {
      final next = await _fetch(cursor: cursor);
      if (_disposed) return;
      state = AsyncData(SearchResults(paged: current.paged.append(next)));
    } on ApiException catch (e) {
      if (_disposed) return;
      state = AsyncData(
        SearchResults(paged: current.paged, loadMoreError: e.message),
      );
    }
  }
}

final searchResultsProvider = AsyncNotifierProvider.autoDispose
    .family<SearchResultsNotifier, SearchResults, SearchQuery>(
      SearchResultsNotifier.new,
    );

/// S-02 の入力状態。
@immutable
class KeywordSearchState {
  const KeywordSearchState({this.keyword, this.category, this.touched = false});

  final String? keyword;
  final String? category;

  /// ユーザーが条件を変えたか。false の間(初期表示)は `search_performed` を記録しない。
  final bool touched;

  SearchQuery get query => SearchQuery(
    keyword: keyword,
    category: category,
    logMethod: touched ? SearchMethods.keyword : null,
  );
}

class KeywordSearchNotifier extends AutoDisposeNotifier<KeywordSearchState> {
  @override
  KeywordSearchState build() => const KeywordSearchState();

  /// 空白だけ・空文字は「キーワードなし」にする。
  void setKeyword(String? value) {
    final trimmed = value?.trim();
    final next = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    if (next == state.keyword) return;
    state = KeywordSearchState(
      keyword: next,
      category: state.category,
      touched: true,
    );
  }

  void setCategory(String? category) {
    if (category == state.category) return;
    state = KeywordSearchState(
      keyword: state.keyword,
      category: category,
      touched: true,
    );
  }
}

final keywordSearchProvider =
    NotifierProvider.autoDispose<KeywordSearchNotifier, KeywordSearchState>(
      KeywordSearchNotifier.new,
    );

/// S-05 で選んだ日付範囲。単日は from == to。
@immutable
class DateRange {
  const DateRange(this.from, this.to);

  final DateTime from;
  final DateTime to;

  bool get isSingleDay => from == to;
}

class DateRangeNotifier extends AutoDisposeNotifier<DateRange?> {
  @override
  DateRange? build() => null;

  /// [end] が null なら単日として扱う。
  void select(DateTime start, DateTime? end) =>
      state = DateRange(start, end ?? start);

  void clear() => state = null;
}

final dateRangeProvider =
    NotifierProvider.autoDispose<DateRangeNotifier, DateRange?>(
      DateRangeNotifier.new,
    );

/// 日付が選ばれたときだけ検索条件になる(未選択は null)。
final dateQueryProvider = Provider.autoDispose<SearchQuery?>((ref) {
  final range = ref.watch(dateRangeProvider);
  if (range == null) return null;
  return SearchQuery(
    dateFrom: range.from,
    dateTo: range.to,
    logMethod: SearchMethods.date,
  );
});

/// S-04 のおすすめ一覧(`recommend(limit: 30)`)。
final recommendListProvider = FutureProvider.autoDispose<List<Event>>((
  ref,
) async {
  ref.watch(currentUserIdProvider);
  final events = await ref.watch(eventRepositoryProvider).recommend(limit: 30);
  ref.read(analyticsProvider).log(AnalyticsEvents.searchPerformed, {
    AnalyticsKeys.method: SearchMethods.recommend,
    AnalyticsKeys.hasKeyword: false,
    AnalyticsKeys.resultCount: events.length,
  });
  return events;
});

/// S-03 でなぞった範囲(閉じた多角形の頂点)。空なら未指定。
class MapAreaNotifier extends AutoDisposeNotifier<List<GeoPoint>> {
  @override
  List<GeoPoint> build() => const [];

  void setPolygon(List<GeoPoint> points) =>
      state = PolygonUtils.closePolygon(points);

  void clear() => state = const [];
}

final mapAreaProvider =
    NotifierProvider.autoDispose<MapAreaNotifier, List<GeoPoint>>(
      MapAreaNotifier.new,
    );

/// 地図検索の結果。[truncated] は件数が多く、取得を途中で打ち切ったことを表す。
@immutable
class MapSearchResult {
  const MapSearchResult({required this.events, required this.truncated});

  final List<Event> events;
  final bool truncated;
}

/// bbox 取得で最大何ページ読むか(50件 × 4 = 最大200件)。
const int kMapMaxPages = 4;
const int kMapPageSize = 50;

/// 範囲をなぞる前に地図へ出すピン。愛媛県全体の外接矩形で `search(bbox:)` し、
/// 緯度経度のある開催前のイベントを(最大 [kMapMaxPages] ページ分)集める。取得に失敗してもピンが出ないだけにする。
final mapOverviewProvider = FutureProvider.autoDispose<List<Event>>((
  ref,
) async {
  ref.watch(currentUserIdProvider);
  final repository = ref.watch(eventRepositoryProvider);
  final bbox = EventRepository.bboxOf(131.9, 32.8, 133.8, 34.4);
  final found = <Event>[];
  String? cursor;
  try {
    for (var page = 0; page < kMapMaxPages; page++) {
      final paged = await repository.search(
        bbox: bbox,
        limit: kMapPageSize,
        cursor: cursor,
      );
      found.addAll(
        paged.items.where((e) => e.latitude != null && e.longitude != null),
      );
      cursor = paged.nextCursor;
      if (!paged.hasMore || cursor == null) break;
    }
  } on ApiException {
    return found;
  }
  return found;
});

/// なぞった範囲の外接矩形で `search(bbox:)` し、`PolygonUtils.isPointInPolygon` で多角形内に絞る。
/// 緯度経度が無いイベントは対象外。範囲未指定なら null。
final mapSearchResultsProvider = FutureProvider.autoDispose<MapSearchResult?>((
  ref,
) async {
  final polygon = ref.watch(mapAreaProvider);
  final bounds = PolygonUtils.boundingBox(polygon);
  if (bounds == null || polygon.length < 4) return null; // 閉じた三角形以上

  final repository = ref.watch(eventRepositoryProvider);
  final bbox = EventRepository.bboxOf(
    bounds.minLng,
    bounds.minLat,
    bounds.maxLng,
    bounds.maxLat,
  );
  final found = <Event>[];
  String? cursor;
  var truncated = false;
  for (var page = 0; page < kMapMaxPages; page++) {
    final paged = await repository.search(
      bbox: bbox,
      limit: kMapPageSize,
      cursor: cursor,
    );
    for (final e in paged.items) {
      final lat = e.latitude;
      final lng = e.longitude;
      if (lat == null || lng == null) continue;
      if (PolygonUtils.isPointInPolygon(GeoPoint(lat, lng), polygon)) {
        found.add(e);
      }
    }
    cursor = paged.nextCursor;
    if (!paged.hasMore || cursor == null) break;
    truncated = page == kMapMaxPages - 1;
  }

  ref.read(analyticsProvider).log(AnalyticsEvents.searchPerformed, {
    AnalyticsKeys.method: SearchMethods.map,
    AnalyticsKeys.hasKeyword: false,
    AnalyticsKeys.resultCount: found.length,
  });
  return MapSearchResult(events: found, truncated: truncated);
});
