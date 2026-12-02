import '../../domain/models/point_exchange_rule.dart';
import '../../domain/models/transport_ticket.dart';
import '../../domain/repositories/point_exchange_service.dart';
import '../../domain/repositories/point_service.dart';
import '../../domain/repositories/transport_partner_service.dart';
import 'api_client.dart';
import 'serializers/point_exchange_rule_serializer.dart';
import 'serializers/transport_ticket_serializer.dart';

/// ポイントサービスのAWS実装
///
/// PointService、PointExchangeService、TransportPartnerServiceの3つの
/// インターフェースをAWS API経由で実装する。
/// サーバー側（Lambda + RDS PostgreSQL）がアトミックなポイント管理を担当し、
/// 全取引の監査ログ（タイムスタンプ、金額、理由、タイプ、関連エンティティID）を保持する。
///
/// Requirements: 7.1, 7.2, 7.3, 7.4, 7.5, 7.6
class AwsPointService
    implements PointService, PointExchangeService, TransportPartnerService {
  final ApiClient _client;

  /// ポイント残高の上限値
  static const int maxBalance = 999999999;

  /// ポイント交換のタイムアウト（3秒以内）
  static const Duration exchangeTimeout = Duration(seconds: 3);

  AwsPointService(this._client);

  // ===================================================================
  // PointService インターフェース実装
  // ===================================================================

  /// ユーザーの現在ポイント残高を取得する。
  ///
  /// GET /points/balance にリクエストし、サーバー管理の残高を返す。
  /// [userId] ポイント残高を取得するユーザーのID。
  @override
  Future<int> getBalance(String userId) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/points/balance',
      queryParameters: {'user_id': userId},
    );
    return response['balance'] as int;
  }

  /// ポイント加算（チェックイン報酬、イベント参加、リファラル等）
  ///
  /// POST /points/earn にリクエストし、サーバー側でアトミックに加算する。
  /// 残高上限は999,999,999ポイント。超過分は切り捨てられる。
  /// サーバー側で監査ログが記録される（タイムスタンプ、金額、理由、タイプ: earn、関連エンティティID）。
  ///
  /// Requirements 7.1: アトミックインクリメント、上限999,999,999
  /// Requirements 7.6: 監査ログ記録
  ///
  /// [userId] ポイントを付与するユーザーのID。
  /// [amount] 付与するポイント数。
  /// [reason] 付与理由（例: "チェックイン報酬"、"リファラルボーナス"）。
  @override
  Future<void> addPoints({
    required String userId,
    required int amount,
    required String reason,
  }) async {
    await _client.post<Map<String, dynamic>>(
      '/points/earn',
      data: {
        'user_id': userId,
        'amount': amount,
        'reason': reason,
        'transaction_type': 'earn',
      },
    );
  }

  /// ポイント減算（ポイント利用・交換等）
  ///
  /// POST /points/exchange にリクエストし、サーバー側でアトミックに減算する。
  /// 残高不足の場合はfalseを返し、残高は変更されない。
  /// 3秒以内にレスポンスが返される（Requirements 7.2）。
  /// サーバー側で監査ログが記録される（タイムスタンプ、金額、理由、タイプ: deduct、関連エンティティID）。
  ///
  /// Requirements 7.2: 残高検証→アトミック減算、3秒以内
  /// Requirements 7.3: 残高不足時リジェクト（残高変更なし）
  /// Requirements 7.6: 監査ログ記録
  ///
  /// [userId] ポイントを消費するユーザーのID。
  /// [amount] 消費するポイント数。
  /// [reason] 消費理由。
  /// 戻り値: 成功時true、残高不足時false。
  @override
  Future<bool> deductPoints({
    required String userId,
    required int amount,
    required String reason,
  }) async {
    try {
      await _client.post<Map<String, dynamic>>(
        '/points/exchange',
        data: {
          'user_id': userId,
          'amount': amount,
          'reason': reason,
          'transaction_type': 'deduct',
        },
      );
      return true;
    } on ApiException catch (e) {
      // 残高不足エラー（POINT_INSUFFICIENT_BALANCE）の場合はfalseを返す
      if (e.errorCode == 'POINT_INSUFFICIENT_BALANCE') {
        return false;
      }
      // その他のエラーは再スロー
      rethrow;
    }
  }

  // ===================================================================
  // PointExchangeService インターフェース実装
  // ===================================================================

  /// 利用可能なポイント交換ルール一覧を取得する。
  ///
  /// GET /points/exchanges から交換可能な特典一覧を取得する。
  @override
  Future<List<PointExchangeRule>> getAvailableExchanges() async {
    final response = await _client.get<Map<String, dynamic>>(
      '/points/exchanges',
    );

    final items = response['items'] as List<dynamic>?;
    if (items == null || items.isEmpty) {
      return [];
    }

    return items
        .map((item) => PointExchangeRuleSerializer.fromJson(
            item as Map<String, dynamic>))
        .toList();
  }

  /// ポイント交換を実行する。
  ///
  /// POST /points/exchange にリクエストし、サーバー側で
  /// 残高検証→アトミック減算を実行する。
  /// 残高不足の場合はfalseを返し、残高は変更されない。
  /// サーバー側で監査ログが記録される。
  ///
  /// Requirements 7.2: 残高検証→アトミック減算、3秒以内
  /// Requirements 7.3: 残高不足時リジェクト
  /// Requirements 7.6: 監査ログ記録
  ///
  /// [userId] 交換を行うユーザーのID。
  /// [exchangeId] 交換ルールのID。
  /// [points] 消費するポイント数。
  /// 戻り値: 成功時true、失敗時false。
  @override
  Future<bool> executeExchange({
    required String userId,
    required String exchangeId,
    required int points,
  }) async {
    try {
      await _client.post<Map<String, dynamic>>(
        '/points/exchange',
        data: {
          'user_id': userId,
          'exchange_id': exchangeId,
          'amount': points,
          'reason': 'ポイント交換',
          'transaction_type': 'deduct',
          'related_entity_id': exchangeId,
        },
      );
      return true;
    } on ApiException catch (e) {
      // 残高不足エラーの場合はfalseを返す
      if (e.errorCode == 'POINT_INSUFFICIENT_BALANCE') {
        return false;
      }
      rethrow;
    }
  }

  // ===================================================================
  // TransportPartnerService インターフェース実装
  // ===================================================================

  /// 指定地域で利用可能な乗車券一覧を取得する。
  ///
  /// GET /transport/tickets?region_id=xxx で利用可能な乗車券を取得。
  /// [regionId] 対象地域のID。
  @override
  Future<List<TransportTicket>> getAvailableTickets(String regionId) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/transport/tickets',
      queryParameters: {'region_id': regionId},
    );

    final items = response['items'] as List<dynamic>?;
    if (items == null || items.isEmpty) {
      return [];
    }

    return items
        .map((item) => TransportTicketSerializer.fromJson(
            item as Map<String, dynamic>))
        .toList();
  }

  /// ポイントを消費して乗車券を発行する。
  ///
  /// POST /transport/redeem にリクエストし、サーバー側で
  /// ポイントコスト検証→アトミック減算→TransportTicketレコード作成を実行。
  /// 残高不足または無効なチケットタイプの場合はApiExceptionがスローされる。
  /// サーバー側で監査ログが記録される（タイプ: redeem、関連エンティティID: ticketId）。
  ///
  /// Requirements 7.4: ポイントコスト検証→減算→チケット作成
  /// Requirements 7.5: 残高不足/無効チケットタイプ時リジェクト
  /// Requirements 7.6: 監査ログ記録
  ///
  /// [userId] 乗車券を発行するユーザーのID。
  /// [ticketId] 発行する乗車券のID。
  /// [pointsCost] 消費するポイント数。
  /// 戻り値: 発行された乗車券。
  /// 例外: 残高不足時または無効チケットタイプ時にApiExceptionをスロー。
  @override
  Future<TransportTicket> redeemTicket({
    required String userId,
    required String ticketId,
    required int pointsCost,
  }) async {
    final ticket = await _client.post<TransportTicket>(
      '/transport/redeem',
      data: {
        'user_id': userId,
        'ticket_id': ticketId,
        'points_cost': pointsCost,
      },
      fromJson: (json) => TransportTicketSerializer.fromJson(json),
    );
    return ticket;
  }

  // ===================================================================
  // 取引履歴
  // ===================================================================

  /// ポイント取引履歴を取得する。
  ///
  /// GET /points/transactions にリクエストし、全取引の監査ログを取得する。
  /// 各レコードはタイムスタンプ、金額、理由、タイプ、関連エンティティIDを含む。
  ///
  /// Requirements 7.6: 全取引の監査ログ
  ///
  /// [userId] 取引履歴を取得するユーザーのID。
  /// [page] ページ番号（1始まり、省略時は1）。
  /// 戻り値: 取引履歴レコードのリスト。
  Future<List<PointTransaction>> getTransactionHistory({
    required String userId,
    int page = 1,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/points/transactions',
      queryParameters: {
        'user_id': userId,
        'page': page,
      },
    );

    final items = response['items'] as List<dynamic>?;
    if (items == null || items.isEmpty) {
      return [];
    }

    return items
        .map((item) =>
            PointTransaction.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}

/// ポイント取引レコード
///
/// 監査ログの各エントリを表現するモデル。
/// Requirements 7.6: タイムスタンプ、金額（最大10桁）、理由（最大255文字）、
/// 取引タイプ（earn/deduct/redeem）、関連エンティティID。
class PointTransaction {
  /// 取引ID
  final String id;

  /// ユーザーID
  final String userId;

  /// 取引金額（正: 獲得、負: 消費）
  final int amount;

  /// 取引理由（最大255文字）
  final String reason;

  /// 取引タイプ: earn（獲得）/ deduct（消費）/ redeem（引換）
  final String transactionType;

  /// 関連エンティティID（イベントID、交換ルールID等）
  final String? relatedEntityId;

  /// 取引日時（UTC）
  final DateTime createdAt;

  const PointTransaction({
    required this.id,
    required this.userId,
    required this.amount,
    required this.reason,
    required this.transactionType,
    this.relatedEntityId,
    required this.createdAt,
  });

  /// JSONからデシリアライズ
  factory PointTransaction.fromJson(Map<String, dynamic> json) {
    return PointTransaction(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      amount: json['amount'] as int,
      reason: json['reason'] as String,
      transactionType: json['transaction_type'] as String,
      relatedEntityId: json['related_entity_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  /// JSONにシリアライズ
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'amount': amount,
      'reason': reason,
      'transaction_type': transactionType,
      'related_entity_id': relatedEntityId,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
