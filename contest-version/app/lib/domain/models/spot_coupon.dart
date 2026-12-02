/// スポットクーポンモデル
///
/// 店舗が任意で設定する「本日限定」クーポン。
/// クーポンが存在する場合のみイベントカード右上に🎟バッジ(20px)を表示。
/// 存在しない場合はUIに一切影響しない（ゼロビジュアルインパクト）。
/// 日付終了時に自動失効する。
class SpotCoupon {
  final String couponId;
  final String eventId;
  final String text; // e.g. "本日限定：ドリンク1杯無料"
  final DateTime expiresAt;

  const SpotCoupon({
    required this.couponId,
    required this.eventId,
    required this.text,
    required this.expiresAt,
  });

  /// クーポンが有効かどうか（現在時刻が有効期限前）
  bool get isValid => DateTime.now().isBefore(expiresAt);

  /// JSONからの生成
  factory SpotCoupon.fromJson(Map<String, dynamic> json) {
    return SpotCoupon(
      couponId: json['coupon_id'] as String,
      eventId: json['event_id'] as String,
      text: json['text'] as String,
      expiresAt: DateTime.parse(json['expires_at'] as String),
    );
  }
}
