import '../models/point_exchange_rule.dart';

/// ポイント交換サービスの抽象インターフェース
/// 【拡張意図】Phase 2でサーバー側ポイント交換APIに差し替え予定
abstract class PointExchangeService {
  /// 利用可能なポイント交換ルール一覧を取得する
  Future<List<PointExchangeRule>> getAvailableExchanges();

  /// ポイント交換を実行する
  /// [userId] 交換を行うユーザーのID
  /// [exchangeId] 交換ルールのID
  /// [points] 消費するポイント数
  /// 戻り値: 交換が成功した場合 true、失敗した場合 false
  Future<bool> executeExchange({
    required String userId,
    required String exchangeId,
    required int points,
  });
}
