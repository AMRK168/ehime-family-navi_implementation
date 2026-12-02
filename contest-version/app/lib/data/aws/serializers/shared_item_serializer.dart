import '../../../domain/models/shared_item.dart';

/// SharedItem の JSON シリアライザ
class SharedItemSerializer {
  static SharedItem fromJson(Map<String, dynamic> json) {
    return SharedItem(
      itemId: json['item_id'] as String,
      sharedByUserId: json['shared_by_user_id'] as String,
      targetGroupId: json['target_group_id'] as String,
      eventId: json['event_id'] as String,
      sharedAt: DateTime.parse(json['shared_at'] as String),
      isSurpriseHidden: json['is_surprise_hidden'] as bool,
    );
  }

  static Map<String, dynamic> toJson(SharedItem item) {
    return {
      'item_id': item.itemId,
      'shared_by_user_id': item.sharedByUserId,
      'target_group_id': item.targetGroupId,
      'event_id': item.eventId,
      'shared_at': item.sharedAt.toUtc().toIso8601String(),
      'is_surprise_hidden': item.isSurpriseHidden,
    };
  }
}
