/// 乗車券モデル
/// 交通パートナーサービスで利用する乗車券データを表現する
class TransportTicket {
  /// 乗車券の一意識別子
  final String ticketId;

  /// 乗車券名称（例: "1日乗車券"）
  final String name;

  /// 交換に必要なポイント数
  final int pointsCost;

  /// 有効期間タイプ（"day" = 1日有効 / "trip" = 1回乗車）
  final String validityType;

  /// 対象地域ID
  final String regionId;

  /// 使用済みフラグ
  final bool isUsed;

  /// 有効開始日時
  final DateTime? validFrom;

  /// 有効終了日時
  final DateTime? validUntil;

  const TransportTicket({
    required this.ticketId,
    required this.name,
    required this.pointsCost,
    required this.validityType,
    required this.regionId,
    this.isUsed = false,
    this.validFrom,
    this.validUntil,
  });

  /// JSONシリアライズ
  Map<String, dynamic> toJson() => {
        'ticketId': ticketId,
        'name': name,
        'pointsCost': pointsCost,
        'validityType': validityType,
        'regionId': regionId,
        'isUsed': isUsed,
        'validFrom': validFrom?.toIso8601String(),
        'validUntil': validUntil?.toIso8601String(),
      };

  /// JSONデシリアライズ
  factory TransportTicket.fromJson(Map<String, dynamic> json) {
    return TransportTicket(
      ticketId: json['ticketId'] as String,
      name: json['name'] as String,
      pointsCost: json['pointsCost'] as int,
      validityType: json['validityType'] as String,
      regionId: json['regionId'] as String,
      isUsed: json['isUsed'] as bool? ?? false,
      validFrom: json['validFrom'] != null
          ? DateTime.tryParse(json['validFrom'] as String)
          : null,
      validUntil: json['validUntil'] != null
          ? DateTime.tryParse(json['validUntil'] as String)
          : null,
    );
  }
}
