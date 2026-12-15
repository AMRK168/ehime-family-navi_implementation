import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../core/api/api_response.dart';
import '../models/event.dart';
import '../models/event_submission.dart';
import '../models/listing_request.dart';

/// 事業者アカウントと掲載管理 API(business_listing_spec_v2.md 4〜6章)。
/// 権限はサーバーがゲスト ID(ログイン情報)で判定する。アプリからコードやヘッダーは送らない。
/// 事業者でなければ掲載管理の API は `403 FORBIDDEN`、他の事業者のイベントは `404 NOT_FOUND`。
class BusinessRepository {
  const BusinessRepository(this._dio);

  final Dio _dio;

  static String _listing(String eventId) =>
      '/my-listings/${Uri.encodeComponent(eventId)}';

  /// `GET /me/business`。この端末(ゲスト)が事業者のメンバーか。
  Future<bool> me() => guardApi(() async {
    final res = await _dio.get<dynamic>('/me/business');
    return res.dataMap['isBusiness'] as bool;
  });

  /// `POST /business-links/redeem`。引き継ぎコード(`LINK-XXXX-XXXX`)でこの端末を事業者に加える。
  /// 無効・使用済み・期限切れは `404 NOT_FOUND`、失敗が続くと `429 RATE_LIMITED`。
  Future<bool> redeem(String code) => guardApi(() async {
    final res = await _dio.post<dynamic>(
      '/business-links/redeem',
      data: {'code': code},
    );
    return res.dataMap['isBusiness'] as bool;
  });

  /// `GET /my-listings`。自分の事業者のイベント(取り下げ・掲載期間切れも含む)。
  Future<List<Event>> myListings() => guardApi(() async {
    final res = await _dio.get<dynamic>('/my-listings');
    return res.dataList.map(Event.fromJson).toList();
  });

  /// `PUT /my-listings/{eventId}/schedule`。期間を延ばす・移すのは `400`、取り下げ済みは `409`。
  Future<Event> updateSchedule(String eventId, SchedulePatch patch) =>
      guardApi(() async {
        final res = await _dio.put<dynamic>(
          '${_listing(eventId)}/schedule',
          data: patch.toJson(),
        );
        return Event.fromJson(res.dataMap);
      });

  /// `POST /my-listings/{eventId}/withdraw`。すぐ非公開になる。
  Future<Event> withdraw(String eventId) => guardApi(() async {
    final res = await _dio.post<dynamic>('${_listing(eventId)}/withdraw');
    return Event.fromJson(res.dataMap);
  });

  /// `POST /my-listings/{eventId}/requests`。運営への連絡(変更の申請・相談)。
  Future<ListingRequest> createRequest(
    String eventId,
    ListingRequestDraft draft,
  ) => guardApi(() async {
    final res = await _dio.post<dynamic>(
      '${_listing(eventId)}/requests',
      data: draft.toJson(),
    );
    return ListingRequest.fromJson(res.dataMap);
  });

  /// `GET /my-listings/requests`。送った連絡(新しい順)。[eventId] で絞り込める。
  Future<List<ListingRequest>> listRequests({String? eventId}) =>
      guardApi(() async {
        final res = await _dio.get<dynamic>(
          '/my-listings/requests',
          queryParameters: {'eventId': ?eventId},
        );
        return res.dataList.map(ListingRequest.fromJson).toList();
      });
}
