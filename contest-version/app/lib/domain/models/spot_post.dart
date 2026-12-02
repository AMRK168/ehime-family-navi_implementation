/// 投稿データモデル
/// チェックイン連動投稿機能で使用するスポット投稿のデータクラス
class SpotPost {
  final String postId;
  final String userId;
  final String nickname;
  final String spotId;
  final String eventId;
  final String spotName;
  final String text; // 最大100文字
  final String? imageUrl; // S3署名URL（任意）
  final String? videoUrl; // トランスコード済み動画CDN URL（任意）
  final String? thumbnailUrl; // 動画サムネイルCDN URL（任意）
  final String mediaType; // 'text', 'image', 'video'
  final DateTime createdAt;
  final int wantToGoCount;
  final String regionId;
  final bool isWantedByMe; // サーバーから返される行きたい済みフラグ

  const SpotPost({
    required this.postId,
    required this.userId,
    required this.nickname,
    required this.spotId,
    required this.eventId,
    required this.spotName,
    required this.text,
    this.imageUrl,
    this.videoUrl,
    this.thumbnailUrl,
    this.mediaType = 'text',
    required this.createdAt,
    required this.wantToGoCount,
    required this.regionId,
    this.isWantedByMe = false,
  });

  /// フィールドを更新するためのコピーメソッド
  SpotPost copyWith({
    int? wantToGoCount,
    String? videoUrl,
    String? thumbnailUrl,
    String? mediaType,
    bool? isWantedByMe,
  }) {
    return SpotPost(
      postId: postId,
      userId: userId,
      nickname: nickname,
      spotId: spotId,
      eventId: eventId,
      spotName: spotName,
      text: text,
      imageUrl: imageUrl,
      videoUrl: videoUrl ?? this.videoUrl,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      mediaType: mediaType ?? this.mediaType,
      createdAt: createdAt,
      wantToGoCount: wantToGoCount ?? this.wantToGoCount,
      regionId: regionId,
      isWantedByMe: isWantedByMe ?? this.isWantedByMe,
    );
  }
}
