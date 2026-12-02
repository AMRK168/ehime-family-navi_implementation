import '../../domain/models/event.dart';
import '../../domain/models/family_profile.dart';
import '../../domain/repositories/event_provider.dart';
import 'api_client.dart';
import 'serializers/event_serializer.dart';

/// AWS API経由でイベント情報を取得・更新するEventProviderの実装
///
/// Requirements 4.6: 既存のEventProviderインターフェースを変更せずに実装する。
/// Requirements 4.1: キーワード検索（1〜100文字）で3秒以内にレスポンス。
/// Requirements 4.2: 地理検索（lat, lng, radius最大50km）で3秒以内にレスポンス。
/// Requirements 4.3: 日付範囲フィルター（start/end inclusive）。
/// Requirements 4.4: カテゴリフィルター（OR論理）。
/// Requirements 4.7: サーバーエラー時10秒以内にエラーインディケーション返却。
/// Requirements 4.8: 0件マッチ時は空リスト返却（エラーなし）。
class AwsEventProvider implements EventProvider {
  final ApiClient _client;

  /// 検索結果の最大件数
  static const int _maxResults = 50;

  /// AwsEventProviderを初期化する。
  ///
  /// [client] API通信に使用するApiClientインスタンス。
  AwsEventProvider(this._client);

  /// イベント一覧を取得する。
  ///
  /// [profile] からpreferredCategoriesを検索パラメータとして利用する。
  /// キーワード検索、地理検索、日付範囲、カテゴリフィルターを
  /// オプションのクエリパラメータとして送信する。
  /// 結果は最大50件に制限される。
  /// 0件の場合は空リストを返す（エラーなし）。
  @override
  Future<List<Event>> fetchEvents({required FamilyProfile profile}) async {
    final queryParams = <String, dynamic>{
      'limit': _maxResults,
    };

    // カテゴリフィルター（OR論理）
    if (profile.preferredCategories.isNotEmpty) {
      queryParams['categories'] = profile.preferredCategories.join(',');
    }

    final events = await _client.get<List<Event>>(
      '/events',
      queryParameters: queryParams,
      fromJson: (json) => _parseEventList(json),
    );

    return events;
  }

  /// キーワード、地理、日付範囲、カテゴリでイベントを検索する。
  ///
  /// この拡張メソッドは、fetchEventsの基本呼び出しに追加の検索条件を
  /// 付与する場合に使用する。ApiClientのリトライ機構により、
  /// サーバーエラー時は10秒以内にApiExceptionがスローされる。
  Future<List<Event>> searchEvents({
    String? keyword,
    double? lat,
    double? lng,
    double? radius,
    DateTime? startDate,
    DateTime? endDate,
    List<String>? categories,
  }) async {
    final queryParams = <String, dynamic>{
      'limit': _maxResults,
    };

    // キーワード検索（1〜100文字）
    if (keyword != null && keyword.isNotEmpty) {
      queryParams['keyword'] = keyword;
    }

    // 地理検索（lat, lng, radius in km, max 50km）
    if (lat != null && lng != null && radius != null) {
      queryParams['lat'] = lat;
      queryParams['lng'] = lng;
      queryParams['radius'] = radius;
    }

    // 日付範囲フィルター（inclusive）
    if (startDate != null) {
      queryParams['startDate'] = startDate.toUtc().toIso8601String();
    }
    if (endDate != null) {
      queryParams['endDate'] = endDate.toUtc().toIso8601String();
    }

    // カテゴリフィルター（OR論理、カンマ区切り）
    if (categories != null && categories.isNotEmpty) {
      queryParams['categories'] = categories.join(',');
    }

    final events = await _client.get<List<Event>>(
      '/events',
      queryParameters: queryParams,
      fromJson: (json) => _parseEventList(json),
    );

    return events;
  }

  /// イベント詳細を取得する。
  ///
  /// [eventId] 取得対象のイベントID。
  /// サーバーエラー時はApiExceptionがスローされる（10秒以内）。
  @override
  Future<EventDetail> getEventDetail(String eventId) async {
    final detail = await _client.get<EventDetail>(
      '/events/$eventId',
      fromJson: (json) => EventDetailSerializer.fromJson(json),
    );

    return detail;
  }

  /// イベント情報を更新する（スタッフ/主催者用）。
  ///
  /// Requirements 4.5: スタッフがイベント詳細を更新し、3秒以内にレスポンス。
  /// [updated] 更新するイベントデータ。
  @override
  Future<void> updateEvent(Event updated) async {
    await _client.put<Map<String, dynamic>>(
      '/events/${updated.id}',
      data: EventSerializer.toJson(updated),
    );
  }

  /// イベント情報と説明を更新する（スタッフ/主催者用）。
  ///
  /// Requirements 4.5: スタッフがイベント詳細を更新し、3秒以内にレスポンス。
  /// [updated] 更新するイベントデータ。
  /// [description] 更新する説明文。
  @override
  Future<void> updateEventWithDescription(
      Event updated, String description) async {
    final data = EventSerializer.toJson(updated);
    data['description'] = description;

    await _client.put<Map<String, dynamic>>(
      '/events/${updated.id}',
      data: data,
    );
  }

  /// イベントデータを初期状態にリセットする（開発/テスト用）。
  @override
  Future<void> resetEvents() async {
    await _client.post<Map<String, dynamic>>(
      '/events/reset',
    );
  }

  /// APIレスポンスJSONからイベントリストをパースする。
  ///
  /// レスポンス形式: { "items": [...], "total": N }
  /// itemsが空の場合は空リストを返す（Requirements 4.8）。
  List<Event> _parseEventList(Map<String, dynamic> json) {
    final items = json['items'] ?? json['events'];
    if (items == null || items is! List) {
      return [];
    }

    return items
        .map((item) =>
            EventSerializer.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
