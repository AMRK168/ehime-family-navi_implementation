/// お知らせモデル
/// 商工会管理者が投稿する「お知らせ」記事を表現する。
/// カテゴリ: general（一般）, event（イベント）, maintenance（メンテナンス）, urgent（緊急）
class Announcement {
  /// お知らせの一意識別子
  final String announcementId;

  /// お知らせタイトル
  final String title;

  /// お知らせ本文
  final String body;

  /// カテゴリ（general, event, maintenance, urgent）
  final String category;

  /// 公開日時
  final DateTime? publishedAt;

  const Announcement({
    required this.announcementId,
    required this.title,
    required this.body,
    required this.category,
    this.publishedAt,
  });

  /// JSON形式にシリアライズ
  Map<String, dynamic> toJson() => {
        'announcement_id': announcementId,
        'title': title,
        'body': body,
        'category': category,
        'published_at': publishedAt?.toIso8601String(),
      };

  /// JSONからデシリアライズ
  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      announcementId: json['announcement_id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      category: json['category'] as String? ?? 'general',
      publishedAt: json['published_at'] != null
          ? DateTime.tryParse(json['published_at'] as String)
          : null,
    );
  }
}
