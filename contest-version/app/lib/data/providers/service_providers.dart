/// 各種サービスのProvider（ポイント・スポンサー・共有・投稿等）
///
/// AWS APIクライアント経由で全サービスにアクセスする。
/// サーバー障害時はエラーをUIに伝搬し、ユーザーに正確な状態を表示する。
library;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/feature_flags.dart';
import '../../domain/models/announcement.dart';
import '../../domain/models/posting_right.dart';
import '../../domain/models/spot_post.dart';
import '../../domain/repositories/post_service.dart';
import '../../domain/repositories/recommendation_engine.dart';
import '../../domain/repositories/sharing_service.dart';
import '../../domain/repositories/poll_service.dart';
import '../../domain/repositories/sponsor_service.dart';
import '../../domain/repositories/point_service.dart';
import '../../domain/repositories/welfare_auth_service.dart';
import '../../services/notification_service.dart';
import '../aws/aws_account_service.dart';
import '../aws/aws_announcement_service.dart';
import '../aws/aws_posting_rights_service.dart';
import '../aws/aws_point_exchange_service.dart';
import '../aws/aws_post_service.dart';
import '../aws/aws_point_service.dart';
import '../aws/aws_preferences_service.dart';
import '../aws/aws_push_notification_service.dart';
import '../aws/aws_recommendation_api_service.dart';
import '../aws/aws_recommendation_engine.dart';
import '../aws/aws_group_service.dart';
import '../aws/instagram_service.dart';
import '../mock/mock_recommendation_engine.dart';
import 'aws_provider_switch.dart';
import 'aws_service_providers.dart';
import 'checkin_providers.dart';

/// グループサービス
/// AWS API Gateway経由でRDS PostgreSQLのグループデータにアクセスする。
final groupServiceProvider = Provider<AwsGroupService>((ref) {
  return AwsGroupService(ref.read(apiClientProvider));
});

/// 共有サービス（AWS実装待ち - 現時点ではUI非表示推奨）
/// TODO: AWS実装完了後にAwsSharingServiceに差し替え
final sharingServiceProvider = Provider<SharingService>((ref) {
  throw UnimplementedError('SharingService: AWS実装未完了。この機能は現在利用できません。');
});

/// 投票サービス（AWS実装待ち - 現時点ではUI非表示推奨）
/// TODO: AWS実装完了後にAwsPollServiceに差し替え
final pollServiceProvider = Provider<PollService>((ref) {
  throw UnimplementedError('PollService: AWS実装未完了。この機能は現在利用できません。');
});

/// スポンサーサービス（AWS実装待ち）
/// TODO: Lambda側にスポンサーAPIを追加後、AwsSponsorServiceに差し替え
final sponsorServiceProvider = Provider<SponsorService>((ref) {
  throw UnimplementedError('SponsorService: AWS実装未完了。この機能は現在利用できません。');
});

/// ポイントサービス（AWS直接指定 - フォールバックなし）
/// お金に相当するデータのため、サーバー障害時はエラー表示する
final pointServiceProvider = Provider<PointService>((ref) {
  return AwsPointService(ref.read(apiClientProvider));
});

/// 福利厚生会社認証サービスプロバイダー（AWS実装待ち）
/// TODO: OAuth連携実装後にAwsWelfareAuthServiceに差し替え
final welfareAuthServiceProvider = Provider<WelfareAuthService>((ref) {
  throw UnimplementedError('WelfareAuthService: AWS実装未完了。この機能は現在利用できません。');
});

/// スポンサーイベント一覧
final sponsorEventsProvider = FutureProvider<List<SponsorEvent>>((ref) async {
  final sponsorService = ref.watch(sponsorServiceProvider);
  return sponsorService.fetchSponsorEvents();
});

/// ポイント残高
final pointBalanceProvider = FutureProvider<int>((ref) async {
  final pointService = ref.watch(pointServiceProvider);
  final userId = ref.watch(currentUserIdProvider);
  return pointService.getBalance(userId);
});

/// AIおすすめエンジンプロバイダー
final recommendationEngineProvider = Provider<RecommendationEngine>((ref) {
  return AwsProviderSwitch.resolveService<RecommendationEngine>(
    flagEnabled: FeatureFlags.enableAwsRecommendation,
    awsFactory: () => AwsRecommendationEngine(ref.read(apiClientProvider)),
    mockInstance: MockRecommendationEngine(),
    serviceName: 'RecommendationEngine',
  );
});

/// 通知サービスプロバイダー
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

/// 投稿サービスプロバイダー（AWS直接指定 - フォールバックなし）
/// ユーザーが文字入力して送信する処理のため、サーバー障害時はエラー表示する
final postServiceProvider = Provider<PostService>((ref) {
  return AwsPostService(ref.read(apiClientProvider));
});

/// 投稿フィード取得
final postsProvider = FutureProvider<List<SpotPost>>((ref) async {
  if (!FeatureFlags.enableSpotPosts) return [];
  final postService = ref.watch(postServiceProvider);
  final posts = await postService.fetchPosts(regionId: 'ehime');

  // サーバーから返されたis_wanted_by_meフラグでローカル状態を初期化
  // ※ 既にローカルで値がセットされている場合は上書きしない（楽観的更新を保持）
  final currentLocal = ref.read(wantToGoPostIdsProvider);
  if (currentLocal.isEmpty) {
    final wantedIds = posts
        .where((p) => p.isWantedByMe)
        .map((p) => p.postId)
        .toSet();
    ref.read(wantToGoPostIdsProvider.notifier).state = wantedIds;
  }

  return posts;
});

/// 「行きたい」を押した投稿IDのセット
final wantToGoPostIdsProvider = StateProvider<Set<String>>((ref) => {});

// ========================================
// 実証実験向け機能 Provider
// ========================================

/// お知らせサービスプロバイダー
/// AWS API Gateway経由でannouncementsテーブルからお知らせを取得する。
final announcementServiceProvider = Provider<AwsAnnouncementService>((ref) {
  return AwsAnnouncementService(ref.read(apiClientProvider));
});

/// お知らせ一覧プロバイダー
/// 公開中のお知らせをFutureProviderとして提供する。
final announcementsProvider = FutureProvider<List<Announcement>>((ref) async {
  final service = ref.watch(announcementServiceProvider);
  return service.fetchAnnouncements();
});

/// ポイント交換サービスプロバイダー
/// 交換ルール取得・交換実行・チケット取得を担当する。
final pointExchangeServiceProvider = Provider<AwsPointExchangeService>((ref) {
  return AwsPointExchangeService(ref.read(apiClientProvider));
});

/// アカウントサービスプロバイダー
/// アカウント削除を担当する。不可逆操作のためUI側で十分な確認フローを経ること。
final accountServiceProvider = Provider<AwsAccountService>((ref) {
  return AwsAccountService(ref.read(apiClientProvider));
});

/// プッシュ通知サービスプロバイダー
/// FCMデバイストークンの登録・解除を担当する。
/// NOTE: firebase_messagingパッケージ追加後に実際のFCM初期化と連携する。
final pushNotificationServiceProvider =
    Provider<AwsPushNotificationService>((ref) {
  return AwsPushNotificationService(ref.read(apiClientProvider));
});

// ========================================
// AIパーソナライズおすすめ機能 Provider
// ========================================

/// プロフィール嗜好サービスプロバイダー
/// GET/PUT /users/profile/preferences のAPI通信を担当する。
final preferencesServiceProvider = Provider<AwsPreferencesService>((ref) {
  return AwsPreferencesService(ref.read(apiClientProvider));
});

/// おすすめAPIサービスプロバイダー
/// GET /recommendations のAPI通信を担当する。
final recommendationApiServiceProvider =
    Provider<AwsRecommendationApiService>((ref) {
  return AwsRecommendationApiService(ref.read(apiClientProvider));
});

/// AIおすすめイベントプロバイダー
/// サーバー側でパーソナライズされたおすすめイベントを取得する。
/// API未実装時はisPersonalized=false, events=[]を返すので
/// UI側はフォールバック（allEventsProviderから新着5件）を表示する。
final recommendedEventsProvider =
    FutureProvider<RecommendationResult>((ref) async {
  final service = ref.watch(recommendationApiServiceProvider);
  return service.getRecommendations();
});

// ========================================
// チェックイン連動発信権 Provider
// ========================================

/// 発信権サービスプロバイダー
/// GET /posting-rights エンドポイントから有効な発信権を取得する。
final postingRightsServiceProvider = Provider<AwsPostingRightsService>((ref) {
  return AwsPostingRightsService(ref.read(apiClientProvider));
});

/// 有効な発信権一覧プロバイダー
/// 未消費かつ期限内の発信権をFutureProviderとして提供する。
/// API未実装時は空リストを返すためFABグレーアウトになる。
final postingRightsProvider = FutureProvider<List<PostingRight>>((ref) async {
  final service = ref.watch(postingRightsServiceProvider);
  return service.getPostingRights();
});

/// 拡張発信権レスポンスプロバイダー
/// Daily Token情報・アカウント種別・unlimitedフラグを含む。
/// bulletin_screen.dartのFABとpost_screen_with_rights.dartで使用。
final postingRightsExtendedProvider =
    FutureProvider<PostingRightsResponse>((ref) async {
  final service = ref.watch(postingRightsServiceProvider);
  return service.getPostingRightsExtended();
});

// ========================================
// Instagram連携 Provider
// ========================================

/// Instagram連携サービスプロバイダー
///
/// 将来Instagram Graph API接続時に有効化される。
/// 現時点ではスケルトン実装（全メソッドが安全にフォールバック）。
/// FeatureFlags.enableInstagramSync = false のまま維持。
final instagramServiceProvider = Provider<InstagramService>((ref) {
  return InstagramService(ref.read(apiClientProvider));
});
