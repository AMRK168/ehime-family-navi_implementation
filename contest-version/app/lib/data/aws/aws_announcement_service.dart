import 'api_client.dart';
import '../../domain/models/announcement.dart';

/// お知らせ取得サービス
///
/// AWS API Gateway経由でRDS PostgreSQLのannouncementsテーブルから
/// 公開中のお知らせ一覧を取得する。
class AwsAnnouncementService {
  final ApiClient _client;

  AwsAnnouncementService(this._client);

  /// 公開中のお知らせ一覧を取得する
  ///
  /// GET /announcements エンドポイントを呼び出し、
  /// レスポンスJSONをAnnouncementモデルのリストに変換して返す。
  Future<List<Announcement>> fetchAnnouncements() async {
    final response = await _client.get<Map<String, dynamic>>('/announcements');
    final items = (response['announcements'] as List?) ?? [];
    return items
        .map((json) => Announcement(
              announcementId: json['announcement_id'] ?? '',
              title: json['title'] ?? '',
              body: json['body'] ?? '',
              category: json['category'] ?? 'general',
              publishedAt: json['published_at'] != null
                  ? DateTime.tryParse(json['published_at'])
                  : null,
            ))
        .toList();
  }
}
