import '../models/transport_ticket.dart';

/// 交通パートナーサービスの抽象インターフェース
/// 【拡張意図】Phase 2で地域公共交通との連携時に実装を差し替える
abstract class TransportPartnerService {
  /// 指定地域で利用可能な乗車券一覧を取得する
  Future<List<TransportTicket>> getAvailableTickets(String regionId);

  /// ポイントを消費して乗車券を発行する
  Future<TransportTicket> redeemTicket({
    required String userId,
    required String ticketId,
    required int pointsCost,
  });
}
