import '../../../domain/models/spot_post.dart';

/// SpotPost の JSON シリアライザ
class SpotPostSerializer {
  static SpotPost fromJson(Map<String, dynamic> json) {
    // is_wanted_by_me: サーバーからbool/String/intいずれで返ってきても対応
    final rawWanted = json['is_wanted_by_me'];
    final isWanted = rawWanted == true || rawWanted == 'true' || rawWanted == 't' || rawWanted == 1;

    return SpotPost(
      postId: json['post_id'] as String,
      userId: json['user_id'] as String,
      nickname: json['nickname'] as String,
      spotId: json['spot_id'] as String,
      eventId: json['event_id'] as String,
      spotName: json['spot_name'] as String,
      text: json['text'] as String,
      imageUrl: json['image_url'] as String?,
      videoUrl: json['video_url'] as String?,
      thumbnailUrl: json['thumbnail_url'] as String?,
      mediaType: json['media_type'] as String? ?? 'text',
      createdAt: DateTime.parse(json['created_at'] as String),
      wantToGoCount: json['want_to_go_count'] as int,
      regionId: json['region_id'] as String,
      isWantedByMe: isWanted,
    );
  }

  static Map<String, dynamic> toJson(SpotPost post) {
    return {
      'post_id': post.postId,
      'user_id': post.userId,
      'nickname': post.nickname,
      'spot_id': post.spotId,
      'event_id': post.eventId,
      'spot_name': post.spotName,
      'text': post.text,
      'image_url': post.imageUrl,
      'video_url': post.videoUrl,
      'thumbnail_url': post.thumbnailUrl,
      'media_type': post.mediaType,
      'created_at': post.createdAt.toUtc().toIso8601String(),
      'want_to_go_count': post.wantToGoCount,
      'region_id': post.regionId,
      'is_wanted_by_me': post.isWantedByMe,
    };
  }
}
