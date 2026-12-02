/// プロバイダー統合エクスポート
///
/// 【設計意図】
/// app_providers.dart を分割したが、既存のimportを壊さないように
/// 全分割ファイルをここから再エクスポートする。
/// 既存コードの `import 'app_providers.dart'` はそのまま動作する。
///
/// 【分割構成】
/// - chat_providers.dart       : グループチャット・投票・メッセージ
/// - checkin_providers.dart    : チェックイン・不正検知・トークン
/// - event_providers.dart      : イベント取得・検索・SQLite切り替え
/// - user_providers.dart       : ユーザー設定・アカウント・プロフィール
/// - service_providers.dart    : ポイント・スポンサー・共有・投稿・AI
/// - persistence_providers.dart: 永続化・予約済みイベント管理
library;

export 'aws_provider_switch.dart';
export 'aws_service_providers.dart';
export 'chat_providers.dart';
export 'checkin_providers.dart';
export 'coupon_providers.dart';
export 'event_providers.dart';
export 'user_providers.dart';
export 'service_providers.dart';
export 'persistence_providers.dart';
export 'reservation_providers.dart';
export 'weather_providers.dart';
