# えひめファミリーナビ — 現状分析（As-Is）仕様書

> バージョン: 1.0.0
> 作成日: 2026-10-29
> 分析対象: `Completed_0708_ehime`（AWSコンテスト提出・評価済み版）
> 公開版の注記: 分析対象のコンテスト提出版のコードは、このリポジトリには含めていません。旧環境のリソースIDは伏せています。
> 目的: 実証実験に向けた**作り直し**の土台とするため、現行アプリの実装実態を実ソースから正確に記録する。
> 注記: 本書は「現行アプリが実際にどう作られているか」を記録するものであり、理想や将来要件は含めない。作り直し後の仕様は別書（To-Be）に記す。

---

## 0. この分析の背景（なぜ作り直すのか）

現行アプリはコンテストで評価を得たが、実証実験フェーズに入るにあたり以下3つの根本問題が判明している。

1. **イベント収集AIの精度不足・アプリ内機能のバグ多数**
   初期開発で「イベント検索 → チャット追加 → SNS追加」と要件が固まらないまま機能を積み増したことが根本原因。結果、LocaLensのハート・閲覧数カウント・チャットの双方向/リアルタイム性などが不完全なまま残った。
2. **AWS接続先が個人アカウントで、実証実験のランニングコストを賄えない**
   県支給アカウントへ切り替える必要がある。
3. **法的リスク（電気通信事業法）**
   SNS機能・チャット機能は届け出なしでの運用はリスクが大きい。また個人情報を受け取るログイン方式はセキュリティリスクが高い。

→ 壊れかけを再利用するより、正確な仕様を固めて1から作り直す方が労力・安全性ともに優れると判断。本書はその前段の「現状の正確な写し取り」である。

---

## 1. アプリ全体構成（実態）

### 1.1 技術スタック（pubspec 実測ベース）
- Flutter / Dart、状態管理は Riverpod（`flutter_riverpod`）
- HTTP: Dio、ローカルDB: sqflite、KV: shared_preferences / hive
- カレンダー: table_calendar、QR: qr_flutter / mobile_scanner、地図: google_maps_flutter
- 通知: flutter_local_notifications、国際化: intl（`ja_JP`）

### 1.2 アーキテクチャの実態（重要）
現行コードは **2層の実装が混在** している。

| 層 | 内容 | 実態 |
|---|---|---|
| AWS REST実装 | `data/aws/` 配下の各サービス（Cognito認証・イベント・チェックイン・投稿・ポイント・グループ等） | ランタイムフラグ `enableAws*` がデフォルト **全て true**。ポイント・チェックイン・発信権・投稿・グループはAWSに接続。 |
| インメモリ/モック実装 | `groupMessagesProvider` / `groupPollsProvider` / 閲覧数カウント等 | チャット・投票・閲覧数はサーバー非連動のインメモリ。アプリ再起動で消える。 |

> この混在が、現行アプリの不安定さ・バグの温床になっている。

### 1.3 認証の実態（重要）
- **コード上はメール+パスワードのCognito個人認証が実装されている**（`data/aws/auth_service.dart`: `/auth/register`, `/auth/login`, `/auth/refresh`, JWTの`sub`をユーザーID化、パスワード複雑性検証、トークン永続化）。
- **しかし実際のアプリ動作は `currentUserIdProvider` が固定値 `'user_001'`**（`checkin_providers.dart`）で動いており、ログインユーザーIDとアプリ内IDが連動していない。
- `AuthScreen` には「デモモードで入る（テストユーザー）」ボタンがあり、**認証を一切せずに `onAuthenticated()` を直接呼ぶバイパス**が存在する。
- チャットの送信者も「お父さん」固定。

> 結論: 認証基盤は存在するが**実運用レベルで結線されておらず、実質モックユーザーで動作**。作り直しで「ゲストログイン専用」に舵を切るのは、現状からの大きな乖離ではなく、むしろ実態の明確化に近い。

---

## 2. 画面構成（BottomNavigationBar・AppBar）実態

### 2.1 BottomNavigationBar（独自実装「風船型ナビ」`_BalloonNavBar`）

| index | ラベル | アイコン | 画面 | 色 | 表示条件 |
|---|---|---|---|---|---|
| 0 | ホーム | `Icons.home` | `enableSearchRedesign ? SearchMethodScreen : HomeScreen`（現状SearchMethodScreen） | ピンク `0xFFFF8A9B` | 常時 |
| 1 | スケジュール | `Icons.calendar_month` | `ScheduleScreen` | 青 `0xFF7BB8E8` | 常時 |
| 2 | グループ | `Icons.people` | `GroupListScreen` | 黄 `0xFFFFCC4D` | 常時 |
| 3 | LocaLens | `Icons.camera_alt` | `BulletinScreen` | 緑 `0xFF7BC67E` | 常時 |
| 4 | チェックイン | `Icons.check_circle` | `QrScreen` | 紫 `0xFFB48CFF` | `enableQrCode`（=true） |

- `itemCount = enableQrCode ? 5 : 4`。
- LocaLensタブ（index3）再タップで最上部スクロール + `ref.invalidate(postsProvider)`。

### 2.2 AppBar
- **index0（ホーム）のときのみ表示**。他タブは各画面が独自ヘッダーを持つ。
- タイトル「えひめファミリーナビ」。**長押しで管理者デモQRダイアログ**（固定URI `ehime-navi://checkin/sp_001/demo_token`、サーバー差し替え予定のTODOあり）。
- actions:
  - `Icons.badge` → `StaffScreen`（**関係者コード登録済みの場合のみ表示**）
  - `Icons.settings` → `SettingsScreen`（常時）

---

## 3. 画面インベントリ（全画面・実態）

### 3.1 auth/auth_screen.dart — `AuthScreen`
- 役割: ログイン/新規登録（メール+パスワードのCognito認証）。
- UI: グラデーション背景、家族アイコン、ログイン/新規登録トグル、表示名（新規時）・メール・パスワード、ログインボタン、**「デモモードで入る」ボタン**。
- 操作: `_submit()` → `authService.login()`/`register()`。デモボタンは認証せず直接 `onAuthenticated()`。
- 遷移: 認証成功で main.dart が `MainNavigation` へ切替。
- **作り直し時の扱い**: ゲストログイン専用へ全面変更。この画面は廃止または「自動ゲスト発行ローディング」に置換。

### 3.2 home/search_method_screen.dart — `SearchMethodScreen`（ホーム本体）
- 役割: 検索方法選択ハブ。実質のホーム画面。
- UI: オススメ新着（`eventsProvider` 3件・日付バッジ）、ガイドカード、**2×2検索グリッド**（キーワード/なぞって探す(地図)/おすすめ/日付）、保有ポイント表示（`pointBalanceProvider`）、ポイント交換候補（静的リスト、タップはプレースホルダー）。
- 遷移: 各検索画面、オススメ新着→`EventDetailScreen`。地図は`enableMapSearch` false時「準備中」SnackBar。
- **作り直し時の扱い**: ポイント関連表示を削除。検索グリッドは中核機能として維持。

### 3.3 home/home_screen.dart — `HomeScreen`
- **現状フラグ `enableSearchRedesign=true` により未使用（孤立）**。
- **作り直し時の扱い**: 削除。

### 3.4 search/（5画面）
| ファイル | クラス | 備考 |
|---|---|---|
| keyword_search_screen.dart | `KeywordSearchScreen` | キーワード検索 |
| map_search_screen.dart | `MapSearchScreen` | 地図検索（google_maps_flutter、なぞって範囲選択 `PolygonUtils`） |
| recommend_search_screen.dart | `RecommendSearchScreen` | AIおすすめ |
| date_search_screen.dart | `DateSearchScreen` | 日付検索 |
| list_search_screen.dart | `ListSearchScreen` | 一覧検索（**呼び出し経路未確認・孤立の可能性**） |

### 3.5 bulletin/event_detail_screen.dart — `EventDetailScreen`
- 役割: イベント詳細。「家族に共有」トグル（デフォルトtrue）、共有用QR、予約（`ReservationSheet`）。
- **作り直し時の扱い**: コア機能として維持。

### 3.6 schedule/
| ファイル | クラス | 内容 |
|---|---|---|
| schedule_screen.dart | `ScheduleScreen` | table_calendar で予約済みイベントのみ表示（`reservedEventIdsProvider`+`allEventsProvider`） |
| reservation_list_screen.dart | `ReservationListScreen`（推測） | 予約一覧（本体未精査） |

### 3.7 chat/（3画面）— ⚠️ 法的リスク対象（Phase後ろ倒し）
| ファイル | クラス | 実態 |
|---|---|---|
| group_list_screen.dart | `GroupListScreen` | ファミリー/一般グループ一覧、作成/参加/QR招待（`ehime-navi://invite/{code}`）。`AwsGroupService`接続。 |
| family_chat_screen.dart | `FamilyChatScreen` | チャット/投票の2タブ。送信者固定「お父さん」。 |
| general_group_screen.dart | `GeneralGroupScreen` | 同上＋メンバー管理・階級（owner/member/restricted）・ミニプロフィール。 |
- **チャットの実態（重要なバグ原因）**: メッセージは `groupMessagesProvider`（**インメモリStateProvider**）に追加するだけ。**リアルタイム性なし・永続化なし・他端末同期なし**。格納はできるが相互のやり取りにならない。AWS実装（`AwsChatService`/`chatNotifierProvider`）は定義済みだが**UIから未接続**（移行途中の二重実装）。
- 投票も `groupPollsProvider`（インメモリ）。
- **作り直し時の扱い**: 電気通信事業法の届け出完了まで**封鎖**。ページのみ「準備中」表示で用意し、届け出後に開発→解放。

### 3.8 bulletin/bulletin_screen.dart — `BulletinScreen`（LocaLens）— ⚠️ 法的リスク対象
- 役割: 地域SNSフィード（投稿一覧・行きたいリアクション）。
- 付随: `_UserPostsScreen`（ユーザー投稿一覧）、`_LocaLensEventDetailWrapper`。ヘッダー設定アイコン→`SnsProfileSettingsScreen`。
- **ハート/行きたいの実態**: `toggleWantToGo(postId, userId:'current_user')` → `ref.invalidate(postsProvider)`。カウントはサーバー値 `wantToGoCount`。既押しは `isWantedByMe`（サーバー）を `wantToGoPostIdsProvider` へ初期化。**ただし bulletin版は userId を `'current_user'` ハードコード、widgets/post_card.dart 版は `currentUserIdProvider` を使用という実装差異があり、これがハートの不整合の原因**。
- **閲覧数カウントの実態**: `postViewCountsProvider`/`viewedPostIdsProvider`（**クライアント側インメモリ**）。`_recordView` でキー`{userId}_{postId}`が未閲覧なら+1。**サーバー非連動・アプリ再起動で消える**。これが閲覧数が正常に動かない原因。
- **作り直し時の扱い**: SNSは電気通信事業法の届け出完了まで**封鎖**。ページのみ「準備中」で用意。

### 3.9 bulletin/post_screen_with_rights.dart / sns/post_screen_with_rights.dart — `PostScreenWithRights`
- 役割: 発信権選択付き投稿作成。発信権 or Daily Token を選んで `createPost`。
- **⚠️ 同名クラスが2ファイル重複**（bulletin版 / sns版）。
- **作り直し時の扱い**: SNS封鎖に伴い後ろ倒し。重複は解消。

### 3.10 qr/qr_screen.dart — `QrScreen`（チェックイン）
- 役割: 自分のユーザーIDをQR化（`ehime-navi://checkin/user/{userId}`）して提示。NFC/QR切替。ポイント残高表示。
- 実チェックインは `AwsCheckinService.performCheckin`（POST /checkin、サーバーでトークン検証・重複防止・ポイント付与・記録）。
- 発信権: `AwsPostingRightsService`。チェックイン成功→発信権付与はサーバー処理。1イベント1権利・有効期限7日。
- **作り直し時の扱い**: ポイント・SNS封鎖により発信権もチェックインも付与先を失い**死に機能化**。→ このタブ位置（index4）を「**イベント掲載申請タブ**」に転用する（後述）。

### 3.11 profile/
| ファイル | クラス | 内容 |
|---|---|---|
| user_profile_screen.dart | `UserProfileScreen` | プロフィール閲覧（アイコン・名前・一言・バッジ・閲覧数・投稿数・過去投稿）。`enableUserProfileView`。 |
| mini_profile_sheet.dart | `MiniProfileSheet` | チャット内アイコンタップのBottomSheet。**widgets/ にも重複ファイルあり**。 |
- **作り直し時の扱い**: SNS/チャット封鎖に連動して後ろ倒し。

### 3.12 sns/
| ファイル | 内容 |
|---|---|
| sns_profile_settings_screen.dart | `SnsProfileSettingsScreen`（アイコン・ニックネーム20字・ひとこと100字・Instagram連携モック）。保存は `currentUserProfileProvider` state更新のみ |
| post_card.dart / post_form.dart / post_screen_with_rights.dart | widgets/ と重複する投稿UI群 |
- **作り直し時の扱い**: SNS封鎖に連動。重複解消。

### 3.13 settings/（4画面）
| ファイル | クラス | 内容 |
|---|---|---|
| settings_screen.dart | `SettingsScreen` | アカウント状態・外観（テーマ/ダーク）・チェックイン方式・通知・ユーザー情報・関係者コード管理・Instagram連携（`enableInstagramSync` false で非表示）・アプリ情報（v3.1.0+4）・データリセット |
| family_edit_screen.dart | `FamilyEditScreen` | 家族構成編集 |
| preferences_screen.dart | `PreferencesScreen` | AIおすすめ用の家族構成・住所・興味カテゴリ入力 |
| instagram_connect_screen.dart | `InstagramConnectScreen` | Instagram連携トグル（モック） |
- **作り直し時の扱い**: 設定は維持。ポイント/SNS/チャット関連項目は削除または封鎖対応。関係者コード機構は**イベント掲載者の承認コードに転用**。

### 3.14 staff/staff_screen.dart — `StaffScreen`
- 役割: **イベント関係者/主催者向け・実際に稼働**。`registeredStaffCodesProvider` のコードに対応するイベントカード表示。
  - `StaffRole.organizer`（主催者）: イベント編集可（`_EventEditScreen`→`updateEventWithDescription` でDB更新）
  - `StaffRole.stakeholder`（関係者）: QRスキャン参加確認のみ（`CheckinGuardService.attemptCheckin`、ローカル）
- コードは `StaffCodeRegistry`（evt_001〜016までハードコード、例 `AJISAI2026` / `AJISAI2026-S`）。
- AppBarのbadgeアイコンから到達。
- **作り直し時の扱い**: この「コード登録でタブ/機能が解放される」仕組みが、作り直しの**掲載者承認コード方式の土台**になる。

### 3.15 business/business_dashboard_screen.dart — `BusinessDashboardScreen`
- 役割: 店舗事業者向けダッシュボード（スポット管理・投稿管理・Instagram連携・職場体験受入設定）。
- **実態: 全機能がプレースホルダー/モック。`BusinessDashboardScreen` の参照はソース全体で0件 = どこからも遷移されない孤立画面**。
- **作り直し時の扱い**: 削除。必要な要素（事業者の情報管理）は掲載申請・承認フローに再設計。

### 3.16 widgets/（共通Widget）
`event_filter_sort_widget.dart`、`mini_profile_sheet.dart`、`post_card.dart`（`_toggleWantToGo`実装）、`post_form.dart`、`reservation_sheet.dart`（`ReservationSheet`予約BottomSheet）。

---

## 4. FeatureFlags（実測値）

### コンパイル時フラグ（`static const bool`）
- **true**: enableSponsorApi, enablePointSystem, enableAiFacilitation, enableGeneralGroups, enableQrCode, enableCheckinSystem, enableFraudDetection, enableSearchRedesign, enableAiRecommendation, enableMapSearch, enableSqlite, enableSpotPosts, enablePostImages, enablePostVideos, enableAiModeration, enableAccountTypes, enableSnsProfileSettings, enableUserProfileView, enableMiniProfile, enableBusinessDashboard, enableWorkExperience
- **false**: enableExternalReservation, enableNotification, enablePointExchange, enableInstagramSync

> 注: `enableBusinessDashboard=true` でも `BusinessDashboardScreen` への遷移経路はコード上に存在しない（フラグと実装の乖離）。

### AWS移行用ランタイムフラグ（`static bool`、デフォルト全て true）
`enableAwsAuth` を含む全 `enableAws*`（Event/Group/Checkin/Point/Post/Poll/Sponsor/Recommendation/Sharing/FraudDetection/DailyToken/CheckinCount/LocationValidator/PointExchange/TransportPartner/Reservation/WelfareAuth/FileUpload/Notification）。
- `loadAwsFlags(prefs)`: キー `aws_flag_<name>`、未設定時デフォルト true。
- 接続先は **個人のAWSアカウント**（実証実験では県支給アカウントへ切替が必要）。

---

## 5. 主要データモデル（実測フィールド）

| モデル | 主フィールド |
|---|---|
| SpotPost | postId, userId, nickname, spotId, eventId, spotName, text(100字), imageUrl?, videoUrl?, thumbnailUrl?, mediaType(text/image/video), createdAt, wantToGoCount, regionId, isWantedByMe |
| PostingRight | id, eventId, eventTitle, grantedAt, expiresAt, isConsumed（get remainingDays / isValid） |
| UserAccount | userId, displayName, groupIds, accountType(consumer/regionalBusiness/specialBusiness/education), tier?(Tier1〜4), businessStatus?(pending/approved/rejected), accountMode(personal/workplace) |
| StaffCode | code, eventId, eventTitle, role(stakeholder/organizer)。`StaffCodeRegistry`に16件固定 |
| PointRewardConfig | pointsPerConversion(gold100/silver50/bronze20), maxDailyPoints(gold500/silver300/bronze100) |
| MessageData | sender, text, timestamp, isSystemMessage, eventId?（**インメモリ、chat_providers.dart内定義**） |
| PollData | id, groupId, creatorId, question, options, votes, votedUserIds, isOpen（**インメモリ**） |

その他存在するモデル: announcement, chat_message(ChatMessage), checkin_record, checkin_result(sealed), event(Event/EventDetail), family_profile, group, group_role, monthly_checkin_summary, notification_settings, point_exchange_rule, reservation, shared_item, sponsor, spot_coupon, transport_ticket, user_preferences, user_profile, user_settings, weather_hint, work_experience_*。

---

## 6. services/（実測）

| ファイル | 役割 |
|---|---|
| checkin_guard_service.dart | ローカルの重複/不正チェック（StaffScreenのQR参加確認で使用） |
| community_facilitation_service.dart | AIファシリテーション（Bedrock想定） |
| crash_report_service.dart | エラー記録（main.dartで結線、設定画面で閲覧） |
| fuzzy_search_service.dart | あいまい検索 |
| input_validator.dart | 入力バリデーション |
| moderation_service.dart | 投稿モデレーション |
| notification_service.dart | ローカル通知 |
| persistence_service.dart | SharedPreferences永続化（設定/グループ/関係者コード/通知、resetAll） |
| point_rule_engine.dart | ポイント算出（PointRewardConfig.defaultConfig） |
| polygon_utils.dart | 地図検索の多角形内判定（Ray Casting） |
| weather_service.dart | 天気情報 |

---

## 7. 現状の既知バグと根本原因（作り直しで解消する対象）

| 現象 | 実装上の原因 | 根本原因 |
|---|---|---|
| LocaLensのハートが正しく機能しない | bulletin版は userId を `'current_user'` ハードコード、widgets版は `currentUserIdProvider` を使用。ユーザー同定が不整合 | 認証が `user_001` 固定モックのまま結線されていない |
| 閲覧数カウントが正常に動かない | `postViewCountsProvider` がクライアント側インメモリ。サーバー非連動・再起動で消滅 | 要件未確定のまま後付けし、サーバー設計と繋がっていない |
| チャットが相互にやり取りできない（リアルタイム性なし・閲覧不可） | `groupMessagesProvider` がインメモリStateProvider。永続化・同期・リアルタイム購読なし。AWS実装は定義済みだがUI未接続 | 「検索→チャット→SNS」と要件未確定のまま積み増した二重実装 |
| イベント収集AIの精度が低い | 収集に使うAIモデルの指定ミス（推測） | 作り直しで適切なモデルに差し替え |
| 認証とアプリ内IDの不整合 | `currentUserIdProvider='user_001'` 固定。Cognito認証が未結線 | 個人認証を作り込んだが結線しきれず、各機能がモックIDに依存 |

---

## 8. 作り直しに向けた分類（Phaseマッピングのための下準備）

| 現行画面 | 作り直し後の扱い |
|---|---|
| ホーム/検索（SearchMethod + 検索5画面） | **維持（コア）**。ポイント表示は削除 |
| イベント詳細 | **維持（コア）** |
| スケジュール/予約 | **維持（コア）** |
| チェックイン（QrScreen, index4） | **転用**: イベント掲載申請タブへ |
| ポイント（pointBalance, 交換候補） | **削除**（実証実験で死に機能） |
| LocaLens/SNS（bulletin, sns, profile） | **封鎖**（電気通信事業法の届け出完了まで「準備中」ページのみ） |
| チャット/グループ（chat） | **封鎖**（同上） |
| 発信権（PostingRight） | SNS封鎖に連動し後ろ倒し |
| 設定 | **維持**。ポイント/SNS/チャット関連項目を整理 |
| 事業者: StaffScreen + StaffCodeRegistry | **転用**: 掲載者の承認コード方式の土台 |
| 事業者: BusinessDashboardScreen | **削除**（孤立・全機能モック） |
| 認証（AuthScreen・Cognito個人認証） | **ゲストログイン専用へ全面変更** |
| HomeScreen / ListSearchScreen / 重複ファイル群 | **削除**（孤立・重複） |

---

*この As-Is 分析を土台に、作り直し用の仕様（To-Be）を `requirements_v2.md` / `screen_spec_v2.md` 等として別途起こす。*

---

## 付録A. 旧仕様書（requirements.md / technical_spec.md）からの抽出情報

> 旧2ファイルは「AWS個人アカウント前提・ポイント/SNS/チャット/職場体験を作る前提」で書かれており、v2方針と矛盾するため削除した。削除前に、今後も参照価値のある事実のみを以下に退避した。

### A-1. 技術スタックの具体バージョン（旧 technical_spec.md 由来）

| 分類 | 技術 | バージョン |
|---|---|---|
| フレームワーク | Flutter (Dart) | SDK ^3.12.2 |
| 状態管理 | flutter_riverpod | ^2.6.1 |
| HTTP通信 | dio | ^5.4.0 |
| ローカルDB | sqflite | ^2.4.1 |
| KVストア | shared_preferences | ^2.3.4 |
| KVストア（高速） | hive + hive_flutter | ^2.2.3 |
| カレンダー | table_calendar | ^3.1.3 |
| QRコード生成 | qr_flutter | ^4.1.0 |
| QRコードスキャン | mobile_scanner | ^6.0.2 |
| ローカル通知 | flutter_local_notifications | ^18.0.1 |
| 外部URLランチャー | url_launcher | ^6.3.1 |
| UUID生成 | uuid | ^4.5.1 |
| 国際化 | intl | ^0.19.0 |
| テスト | glados（PBT）+ mockito | — |

> v2での扱い: 上記は現行アプリの実測値。v2でもベースは踏襲するが、pubspec.yaml（実体）を正とし、不要パッケージ（qr/mobile_scanner 等チェックイン廃止で不要になるもの）は削る。

### A-2. 旧AWS接続情報（⚠️ 個人アカウントの旧値・破棄対象）

> これらは**前回の個人AWSアカウント**のリソース値。県支給アカウントへの移行で**すべて無効化・破棄される**。記録は「どんな種類の値が必要になるか」の参考用のみ。新しい値は県アカウント構築時に発行される。

| リソース種別 | 旧値（破棄対象・そのまま使わない） |
|---|---|
| API Gateway | `https://<api-id>.execute-api.ap-northeast-1.amazonaws.com/dev/`(公開版では値を省略) |
| Cognito User Pool ID | `ap-northeast-1_<省略>` |
| Cognito Client ID | `<省略>` |
| CloudFront CDN | `<省略>.cloudfront.net` |
| S3 Bucket | `<省略>` |
| Region | `ap-northeast-1`（東京） |

> v2での扱い: 上記は使わない。ただし「API Gateway / 認証基盤 / CDN / ストレージ / リージョン」という**構成要素の種類**は、県アカウントでのバックエンド設計の参考になる。リージョンは東京（ap-northeast-1）を踏襲予定。

### A-3. 検索・通知まわりのロジック（旧仕様書由来・参考）

- **地図検索**: Ray Casting 法でポリゴン内判定（`polygon_utils.dart`）。なぞった範囲内のイベントを抽出。→ v2でも引き継ぐ（screen_spec_v2 S-03）。
- **キーワード検索**: あいまい検索（`fuzzy_search_service.dart`）。→ v2でも引き継ぐ。
- **天気ヒント**: 降水確率40%以上のとき、イベントカード右上にラベル表示。
- **（旧）通知許可期間ロジック**: 月の10〜24日のみAI推薦通知を許可（`isNotificationWindowOpen()`）。→ v2では通知フル実装はPhase 2送りのため当面不使用。参考として記録。
- **（旧）PBTテスト対象**: closePolygonの不変条件、isPointInPolygon判定、キーワード/日付フィルタの結果整合、通知許可期間、リマインド通知生成。→ v2でも検索ロジックのテスト観点として流用可能。

### A-4. 旧仕様書を削除した理由（記録）

旧 `requirements.md` / `technical_spec.md` は以下の理由で削除した。

1. **前提が矛盾**: requirements.md は「AWS接続・ポイント/SNS/チャット/職場体験を作る前提」、technical_spec.md は「全機能モックで動作（AWS接続なし）」と、両者間でも食い違い、v2方針（ゲスト専用・ポイント削除・SNS/チャット封鎖）とも矛盾する。
2. **誤実装の火種**: 開発担当（人/AI）が旧仕様を読むと、v2で削ると決めた機能を作り始めるおそれがある。複数の矛盾仕様が混在すると、どれが正か判断できず初期開発の失敗（要件未確定のまま作る）を再発させる。
3. **有用情報は本付録に退避済み**: 残す価値のある事実（A-1〜A-3）は本書に吸い出した。

→ 以後、v2の正本は `screen_spec_v2.md`（画面）と `analysis_as_is.md`（現状分析・本書）とする。
