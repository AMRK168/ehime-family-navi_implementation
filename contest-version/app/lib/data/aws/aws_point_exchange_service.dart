import 'api_client.dart';
import '../../domain/models/point_exchange_rule.dart';
import '../../domain/models/transport_ticket.dart';

/// ポイント交換サービス
///
/// AWS API Gateway経由でポイント交換ルールの取得、ポイント交換の実行、
/// 所持チケット一覧の取得を行う。
class AwsPointExchangeService {
  final ApiClient _client;

  AwsPointExchangeService(this._client);

  /// 有効な交換ルール一覧を取得する
  ///
  /// GET /points/exchange-rules エンドポイントを呼び出し、
  /// PointExchangeRuleモデルのリストに変換して返す。
  Future<List<PointExchangeRule>> fetchExchangeRules() async {
    final response =
        await _client.get<Map<String, dynamic>>('/points/exchange-rules');
    final items = (response['items'] as List?) ?? [];
    return items
        .map((json) => PointExchangeRule(
              exchangeId: json['exchange_id'] ?? '',
              name: json['name'] ?? '',
              requiredPoints: json['required_points'] ?? 0,
              category: json['category'] ?? '',
              isActive: json['is_active'] ?? true,
            ))
        .toList();
  }

  /// ポイント交換を実行する
  ///
  /// POST /points/exchange エンドポイントにexchange_idを送信し、
  /// 交換結果のレスポンスを返す。
  Future<Map<String, dynamic>> exchangePoints(String exchangeId) async {
    final response = await _client.post<Map<String, dynamic>>(
      '/points/exchange',
      data: {'exchange_id': exchangeId},
    );
    return response;
  }

  /// ユーザーの所持チケット一覧を取得する
  ///
  /// GET /points/tickets エンドポイントを呼び出し、
  /// TransportTicketモデルのリストに変換して返す。
  Future<List<TransportTicket>> fetchTickets() async {
    final response =
        await _client.get<Map<String, dynamic>>('/points/tickets');
    final items = (response['tickets'] as List?) ?? [];
    return items
        .map((json) => TransportTicket(
              ticketId: json['ticket_id'] ?? '',
              name: json['name'] ?? '',
              pointsCost: json['points_cost'] ?? 0,
              validityType: json['validity_type'] ?? 'day',
              regionId: json['region_id'] ?? '',
              isUsed: json['is_used'] ?? false,
              validFrom: json['valid_from'] != null
                  ? DateTime.tryParse(json['valid_from'])
                  : null,
              validUntil: json['valid_until'] != null
                  ? DateTime.tryParse(json['valid_until'])
                  : null,
            ))
        .toList();
  }
}
