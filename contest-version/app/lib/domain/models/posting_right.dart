/// チェックイン連動発信権モデル
///
/// ユーザーがイベントにチェックインした際に付与される投稿権。
/// 1イベント1権利で有効期限7日間。
class PostingRight {
  final String id;
  final String eventId;
  final String eventTitle;
  final DateTime grantedAt;
  final DateTime expiresAt;
  final bool isConsumed;

  const PostingRight({
    required this.id,
    required this.eventId,
    required this.eventTitle,
    required this.grantedAt,
    required this.expiresAt,
    this.isConsumed = false,
  });

  /// 残り日数
  int get remainingDays => expiresAt.difference(DateTime.now()).inDays;

  /// 有効かどうか（未消費かつ期限内）
  bool get isValid => !isConsumed && expiresAt.isAfter(DateTime.now());

  factory PostingRight.fromJson(Map<String, dynamic> json) {
    return PostingRight(
      id: json['id'] as String,
      eventId: json['event_id'] as String,
      eventTitle: json['event_title'] as String? ?? '',
      grantedAt: DateTime.parse(json['granted_at'] as String),
      expiresAt: DateTime.parse(json['expires_at'] as String),
      isConsumed: json['is_consumed'] as bool? ?? false,
    );
  }
}
