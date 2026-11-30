/// 掲載者コードの検証結果(`POST /lister-codes/verify`。api_contract 2.4)。
/// 無効コードは API が `404 NOT_FOUND` を返すため、成功時は常に `valid=true`。
class ListerCode {
  const ListerCode({
    required this.code,
    required this.valid,
    this.ownerEventIds = const [],
  });

  /// 検証に使ったコード(`LISTER-XXXX-XXXX`)。
  final String code;
  final bool valid;
  final List<String> ownerEventIds;

  factory ListerCode.fromJson(
    Map<String, dynamic> json, {
    required String code,
  }) => ListerCode(
    code: code,
    valid: json['valid'] as bool? ?? false,
    ownerEventIds: [
      for (final id in (json['ownerEventIds'] as List<dynamic>? ?? const []))
        id as String,
    ],
  );

  Map<String, dynamic> toJson() => {
    'code': code,
    'valid': valid,
    'ownerEventIds': ownerEventIds,
  };
}
