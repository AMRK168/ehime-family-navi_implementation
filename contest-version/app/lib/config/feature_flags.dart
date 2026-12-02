import 'package:shared_preferences/shared_preferences.dart';

/// フィーチャーフラグ
/// 【拡張意図】各機能を1行のtrue/falseで段階的に有効化する。
/// Phase 2でFirebase Remote Config等に移行すれば、デプロイなしにリモートで切り替え可能。
/// バグ発生時は即座にfalseにして影響を封じ込める安全弁としても機能する。
/// 横展開時は自治体ごとに異なるフラグ設定を持たせることで機能の差別化が可能。
class FeatureFlags {
  // ─── 既存コンパイル時フラグ（変更なし） ───
  static const bool enableSponsorApi = true;           // スポンサーAPI連携
  static const bool enablePointSystem = true;          // ポイントシステムUI表示
  static const bool enableExternalReservation = false; // 外部予約サイト連携（Phase 2で有効化）
  static const bool enableAiFacilitation = true;       // AIファシリテーション（Amazon Bedrock）
  static const bool enableGeneralGroups = true;        // 一般グループ機能
  static const bool enableQrCode = true;               // QR関連機能全体
  static const bool enableCheckinSystem = true;        // チェックイン機能全体
  static const bool enableFraudDetection = true;       // 不正検知（開発・テスト時にfalseで無効化可）
  static const bool enableSearchRedesign = true;       // 検索画面改修
  static const bool enableAiRecommendation = true;     // AIおすすめ通知
  static const bool enableMapSearch = true;            // 地図検索（google_maps_flutter）
  static const bool enableNotification = false;        // 通知設定機能
  static const bool enablePointExchange = false;       // ポイント交換機能
  static const bool enableSqlite = true;               // SQLite永続化（falseならMock/SharedPreferences）
  static const bool enableSpotPosts = true;            // 投稿機能
  static const bool enablePostImages = true;           // 画像投稿（テスト用true）
  static const bool enablePostVideos = true;           // 動画投稿（テスト用true、Phase 2正式有効化）
  static const bool enableAiModeration = true;         // AIモデレーション
  static const bool enableInstagramSync = false;       // Instagram連携
  static const bool enableAccountTypes = true;         // ユーザー種別・事業者ステータス表示
  static const bool enableSnsProfileSettings = true;   // SNSプロフィール設定画面
  static const bool enableUserProfileView = true;      // プロフィール閲覧画面（アイコンタップ遷移）
  static const bool enableMiniProfile = true;          // グループチャット内ミニプロフィール
  static const bool enableBusinessDashboard = true;    // 事業者管理画面
  static const bool enableWorkExperience = true;       // 職場体験マッチング

  // ─── AWS移行用ランタイムフラグ（SharedPreferencesからロード） ───
  // デフォルトはtrue（AWS実装を使用）
  static bool enableAwsAuth = true;
  static bool enableAwsEventService = true;
  static bool enableAwsGroupService = true;
  static bool enableAwsCheckinService = true;
  static bool enableAwsPointService = true;
  static bool enableAwsPostService = true;
  static bool enableAwsPollService = true;
  static bool enableAwsSponsorService = true;
  static bool enableAwsRecommendation = true;
  static bool enableAwsSharingService = true;
  static bool enableAwsFraudDetection = true;
  static bool enableAwsDailyToken = true;
  static bool enableAwsCheckinCount = true;
  static bool enableAwsLocationValidator = true;
  static bool enableAwsPointExchange = true;
  static bool enableAwsTransportPartner = true;
  static bool enableAwsReservation = true;
  static bool enableAwsWelfareAuth = true;
  static bool enableAwsFileUpload = true;
  static bool enableAwsNotification = true;

  /// SharedPreferencesキーのプレフィックス
  static const String _keyPrefix = 'aws_flag_';

  /// フラグ名からセッターへのマッピング
  static final Map<String, void Function(bool)> _flagSetters = {
    'enableAwsAuth': (v) => enableAwsAuth = v,
    'enableAwsEventService': (v) => enableAwsEventService = v,
    'enableAwsGroupService': (v) => enableAwsGroupService = v,
    'enableAwsCheckinService': (v) => enableAwsCheckinService = v,
    'enableAwsPointService': (v) => enableAwsPointService = v,
    'enableAwsPostService': (v) => enableAwsPostService = v,
    'enableAwsPollService': (v) => enableAwsPollService = v,
    'enableAwsSponsorService': (v) => enableAwsSponsorService = v,
    'enableAwsRecommendation': (v) => enableAwsRecommendation = v,
    'enableAwsSharingService': (v) => enableAwsSharingService = v,
    'enableAwsFraudDetection': (v) => enableAwsFraudDetection = v,
    'enableAwsDailyToken': (v) => enableAwsDailyToken = v,
    'enableAwsCheckinCount': (v) => enableAwsCheckinCount = v,
    'enableAwsLocationValidator': (v) => enableAwsLocationValidator = v,
    'enableAwsPointExchange': (v) => enableAwsPointExchange = v,
    'enableAwsTransportPartner': (v) => enableAwsTransportPartner = v,
    'enableAwsReservation': (v) => enableAwsReservation = v,
    'enableAwsWelfareAuth': (v) => enableAwsWelfareAuth = v,
    'enableAwsFileUpload': (v) => enableAwsFileUpload = v,
    'enableAwsNotification': (v) => enableAwsNotification = v,
  };

  /// SharedPreferencesからAWSフラグを一括ロードする。
  /// アプリ起動時に呼び出す。キーが未設定の場合はデフォルト値true（AWS使用）。
  static Future<void> loadAwsFlags(SharedPreferences prefs) async {
    for (final entry in _flagSetters.entries) {
      final key = '$_keyPrefix${entry.key}';
      final value = prefs.getBool(key) ?? true;
      entry.value(value);
    }
  }

  /// フラグを即時更新する（SharedPreferences保存 + インメモリ反映）。
  /// [key] はフラグ名（例: 'enableAwsAuth'）。
  /// [prefs] SharedPreferencesインスタンス。
  /// [value] 設定する値。
  /// 1秒以内に反映される（Requirement 10.5）。
  static Future<void> setFlag(
    SharedPreferences prefs,
    String key,
    bool value,
  ) async {
    final setter = _flagSetters[key];
    if (setter == null) {
      throw ArgumentError('Unknown AWS flag key: $key');
    }
    // インメモリ即時反映
    setter(value);
    // SharedPreferencesに永続化
    await prefs.setBool('$_keyPrefix$key', value);
  }

  /// 全AWSフラグのキー一覧を取得する
  static List<String> get awsFlagKeys => _flagSetters.keys.toList();
}
