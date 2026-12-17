# えひめファミリーナビ v2 — 要件定義書(実装用)

> バージョン: 1.0.0 / 作成日: 2026-11-09
> 位置づけ: [`specs/`](specs/) の v2 仕様書群を「実装単位」に落とした要件定義。実装はこの書と `specs/` の仕様書に従う。
> 前回アプリ(コンテスト提出版。このリポジトリには含めない)は全体像の参考に留め、**コードは流用せず1から構築**する(screen_spec_v2 合意事項10)。

---

## 1. 仕様書の優先順位

食い違いがある場合は次の順で解釈する。

1. 本書(第3章「決定事項」、第6章「契約の補足・変更」)
2. `specs/api_contract_v2.md`(フロント・バックの契約)
3. `specs/screen_spec_v2.md` / `specs/backend_spec_v2.md` / `specs/measurement_spec_v2.md`
4. `specs/coding_guidelines_v2.md` / `specs/design_spec_v2.md`
5. `specs/analysis_as_is.md`(現状記録。要件ではない)

運営とのやりとり(申請ごとのスレッド)と運営の管理画面(ローカル)は `specs/operator_console_spec_v2.md`(2026-12-15、確定・実装済み)。事業者アカウント・料金・開催日程・掲載期間の変更(2026-12-03)は `specs/business_listing_spec_v2.md` にまとめている。この仕様は確定・実装済みで、内容は本書(第3章 D1・D3、5.1、第6章、第10章 No.36〜43)と各仕様書に反映した。

## 2. 目的とスコープ

実証実験(約6ヶ月)向けの「検証装置」を作る。検証する問いは `measurement_spec_v2.md` の Q1〜Q5。

**作る(Phase 1)**: ゲスト自動ログイン、ホーム/検索4種、イベント詳細(予約・来訪記録)、スケジュール/予約一覧、イベント掲載申請、承認コード登録(2026-12-03 に事業者アカウント方式へ変更。D1)、掲載管理、封鎖ページ2種(LINE/Instagram誘導)、設定、利用者属性、行動ログ計測、イベント自動収集(Gemini)、運営用API。

**作らない**: ポイント、チェックイン/QR読取、発信権、SNS(LocaLens)実機能、チャット/グループ実機能、事業者ダッシュボード、Instagram連携、通知のフル実装、アカウント種別、Mock層・Mock/本番切替フラグ。封鎖機能は「バックエンド機構を持たない」こと(S-12/S-13はAPIを呼ばない)。

## 3. 決定事項(未確定事項の既定案)

| # | 項目 | 決定 | 変更が必要なら |
|---|---|---|---|
| D1 | 承認状態の管理 | 事業者アカウント方式(2026-12-03 変更。旧: 承認コード方式)。運営が申請を承認すると、申請したゲストに事業者の権限が付く。権限はサーバーがログイン情報のゲストIDだけで判定する。端末を増やすときは引き継ぎコード(`business_listing_spec_v2.md` 4章) | screen_spec 7章 未確定1 |
| D2 | Phase 2(SNS/チャット) | 今回は作らない。封鎖ページのみ | 未確定2 |
| D3 | 掲載管理タブの出現 | **`GET /me/business` が `isBusiness: true` を返したとき**に出現(2026-12-03 変更。申請完了時点では出さず、承認の後に出る) | 未確定3 |
| D4 | 連絡先電話番号 | **必須**(screen_spec 1章/5章の「任意」は誤記。S-09・backend・contract に統一) | — |
| D5 | AI推薦の方式 | サーバー側ルールベース(開催日の近さ・カテゴリ一致・情報完全度・ユーザー掲載優遇)。個人情報は使わず、任意の匿名属性(興味カテゴリ)のみ加点に使う。LLMは推薦には使わない | 精度が足りなければ実験中に改善 |
| D6 | デザイン | `docs/specs/design/app_theme_reference.dart` を `app/lib/app/theme.dart` に移植。紫×コーラル、標準 NavigationBar(高さ90) | design_spec 6.5 |
| D7 | 収集AI | Gemini(AWS外)。モデルIDは環境変数 `GEMINI_MODEL`(既定 `gemini-3.5-flash-lite`。2026-12 に `gemini-3.5-flash` から変更。development-log 3.11)。Bedrock・VPC・NAT は使わない | backend_spec 8.5.6 |
| D8 | 画像配信 | S3 + CloudFront(OAC)。`imageUrl = ASSET_BASE_URL + "/" + imageKey` | — |
| D9 | API Gateway | HTTP API + JWT Authorizer(Cognito)。`/auth/*` と `/admin/*` は Authorizer なし。ブラウザ版のため CORS を許可(オリジン `*`、Authorization / Content-Type。X-Lister-Code は 2026-12-03 に廃止) | — |
| D10 | 対象プラットフォーム | **ブラウザ専用(Flutter Web)**。Android / iOS 向けの設定・コードは持たない(スマホアプリ版は作らない)。PC幅では中央の縦長カラム(最大600px)に収める | 2026-11-09 にプロジェクトオーナーが決定(スマホアプリ版は作らない) |
| D11 | Web配信 | S3(非公開)+ CloudFront(OAC)。`app/build/web` があれば `cdk deploy` が一緒にアップロード | — |

## 4. 成果物と構成

```
(リポジトリのルート)
├── README.md            概要・構成・起動手順
├── docs/requirements.md 本書
├── backend/             TypeScript(Node 22)。API本体・イベント収集・ローカルAPIサーバー
├── infra/               AWS CDK(TypeScript)
└── app/                 Flutter(Dart)。coding_guidelines_v2 のディレクトリ構成に従う
```

### 4.1 バックエンド方針
- ビジネスロジックは**実行環境に依存しない1系統**。`handle(request) → response` の純粋関数的な入口を持ち、ローカルHTTPサーバーとAWS Lambdaは薄いアダプタとして同じ入口を呼ぶ。
- データ層は `Table` インターフェース(get / put / query / scan / delete)を1つ定義し、実装は2つ(ローカル=JSONファイル、AWS=DynamoDB)。業務ロジックは `Table` にのみ依存する。
- 認証は `AuthProvider` インターフェース。ローカル=HMAC署名の簡易トークン、AWS=Cognito。
- ローカルサーバーは `http://localhost:3000`、データは `backend/.local-data/`(git管理外)。
- 秘密値(Gemini APIキー、運営APIキー等)はコードに書かず環境変数で受ける。

### 4.2 フロント方針
- `coding_guidelines_v2.md` の構成・分割ルール(1ファイル400行上限、画面ごとに役割分割)を厳守。
- 状態管理は Riverpod のみ。遷移は `Navigator` + `MaterialPageRoute`。
- API呼び出しは `repositories/` に集約し、Dio は `core/api/api_client.dart` で単一生成。接続先は `--dart-define=API_BASE_URL=...` の1箇所のみ(既定 `http://localhost:3000`)。
- ユーザーIDは `currentUserIdProvider` 1箇所。

## 5. 機能要件

### 5.1 フロント(画面ID = screen_spec_v2.md)

| ID | 画面 | 要件の要点 |
|---|---|---|
| S-00 | StartupScreen | 保存トークン確認 → なければ `/auth/guest`、あれば `/auth/refresh` で復元、失敗時は再発行 → ホームへ。ログイン画面は存在しない |
| S-01 | HomeScreen | オススメ新着(`/events/recommend`)、2×2検索グリッド、ガイドカード。ポイント表示なし。設定アイコン(AppBar) |
| S-02 | キーワード検索 | キーワードチップ+入力。あいまい検索(サーバー側で正規化・部分一致)。結果はイベントカード |
| S-03 | 地図検索 | Googleマップ上でなぞって範囲指定 → ポリゴン外接矩形で `bbox` 取得 → クライアントで Ray Casting により多角形内を絞り込み |
| S-04 | おすすめ検索 | `/events/recommend` の一覧 |
| S-05 | 日付検索 | `table_calendar` で日付/期間指定 → `dateFrom/dateTo` |
| S-06 | イベント詳細 | 詳細表示、天気ヒントは対象外(天気APIは今回未採用)、家族に共有トグル+共有QR、予約BottomSheet(DatePicker、掲載期限まで)、「行ってきた」(登録/取消、本人のみ非公開)、**AI収集イベントは出典リンク+AI注釈を常時表示**、`missingFields` は「—」表示、ユーザー掲載は注釈なし(掲載者が許可した場合のみ電話表示) |
| S-07 | スケジュール | 予約済みイベントをカレンダー表示。予約すると自動反映 |
| S-08 | 予約一覧 | 一覧とキャンセル(カレンダーからも除外) |
| S-09 | EventSubmitScreen | イベント名・開始日/終了日(日付のみ)・場所・説明(必須)、開催時間(毎日同じ/曜日ごと/未定、1日2つまで)、お休みの日、時間の補足(60字以内)、参加費の料金帯(必須)、「掲載は承認から3か月まで」の注意、画像(任意、presign→S3直PUT)、連絡先電話(必須+注記)、電話掲載可否ラジオ(必須)、申請→完了表示。掲載管理の「再申請」からは前回の内容を入れて開く |
| S-10 | (廃止) | 2026-12-03 に廃止。引き継ぎコードの入力は S-14 |
| S-11 | MyListingsScreen | `/my-listings`(ゲストIDで判定)。各掲載に「日程・お休みを変更」(すぐ反映)、「運営への連絡」(変更の申請/相談と履歴)、「取り下げ」、残り14日以内または終了後は「再申請」。403なら権限を取り直してタブを隠す |
| S-12 | GroupLockedScreen | 準備中表示+「LINEを開く」。**APIを呼ばない**(計測ログのみ) |
| S-13 | LocaLensLockedScreen | 準備中表示+「Instagramを開く」。**APIを呼ばない**(計測ログのみ) |
| S-14 | SettingsScreen | テーマ(ライト/ダーク)、ニックネーム(端末内のみ)、属性設定への導線、「事業者の引き継ぎ」(引き継ぎコード `LINK-XXXX-XXXX` の入力。`POST /business-links/redeem`)、アプリ情報(バージョン・ライセンス・クラッシュログ・プライバシーポリシー)、データリセット |
| S-15 | UserAttributeScreen | 家族構成・年代・愛媛県市町村・興味カテゴリ。全て任意の選択式。保存で `PUT /attributes`。掲載申請の連絡先とは一切結合しない |

タブ構成: ホーム / スケジュール / グループ(封鎖) / LocaLens(封鎖) / イベント掲載 / [掲載管理=`GET /me/business` が true のときのみ]。

### 5.2 計測(measurement_spec_v2.md)
- `core/analytics/` に集約。`log(eventType, payload)`、バッチ送信(10件または30秒、アプリ停止時にflush)、失敗時はローカルキューに保持して再送。
- 2.1章のログ一覧を全て実装。`event_impression` は同一画面表示中の同一カードで1回。
- 電話番号・氏名等は payload に入れない。サーバーも禁止キーを除去する。

### 5.3 バックエンド(backend_spec_v2.md / api_contract_v2.md)
- API: 契約の全エンドポイント+第6章の追加分。
- イベント収集: `SourceSites` の `enabled=true` を対象に1日1回。`feed`(iCal直接解析、RSS/Atomは本文化してGemini)、`html`(本文抽出 → Gemini構造化出力)。8.5.7の4段構え(スキーマ、除外基準、0件許可、サーバー検証)を実装。ページ内容ハッシュが前回と同じならスキップ。robots.txt を尊重。一部サイトが失敗しても継続。実行結果を `CollectionRuns` と `SourceSites.lastResult` に記録。
- 位置情報: 収集イベントの `locationName` は Google Geocoding API(キーは環境変数 `GOOGLE_GEOCODING_API_KEY`)で緯度経度を補完する。キーが無い・使えないときだけ国土地理院の住所検索(厳格版)にフォールバックする。取得の基準・保存期間は10章の No.24〜26。
- 運営用API: 申請一覧・承認(イベント公開+申請したゲストに事業者の権限+電話番号の掲載可否反映。2026-12-03 にコード発行から変更)・事業者と引き継ぎコード・掲載者からの連絡の処理・収集元サイトCRUD(`permissionType` 必須)。`X-Admin-Key` で保護。

## 6. 契約の補足・変更(`api_contract_v2.md` への追記。本書が優先)

1. **Event に任意項目を追加**: `createdAt`、`contactPhone`(`phonePublishAllowed=true` の掲載のみ)、`priceBand`(`free|upTo1000|upTo3000|over3000|unknown`)、`hours`(`{mode:'unknown'}` / `{mode:'daily', slots}` / `{mode:'weekly', days:{sun..sat}}`)、`closedDates`(`YYYY-MM-DD[]`)、`hoursNote`(2026-12-03 追加)。`/my-listings` のみ `submissionStatus`(`published|withdrawn`)・`approvedAt`・`expiresAt`・`expired`。`latitude/longitude/startDate/endDate/description/locationName/imageUrl` は null 可(`completeness=partial` 用)。
2. **`GET /events` の追加クエリ**: `sort=startDate|newest`(既定 `startDate` 昇順)。`dateFrom/dateTo` 指定が無い場合は**終了済みイベントを除外**する。`keyword` は空白区切りの AND、title/description/locationName/category を対象に全角半角・大小文字を正規化して部分一致。`bbox` は緯度経度が null のイベントを除外。
3. **backend_spec 4章のAPI一覧に追加**: `/visits`(GET/POST/DELETE)、`/uploads/presign`。
4. **ページング**: `cursor` は不透明文字列(実装はオフセットのbase64)。`limit` 既定20、最大50。
5. **`POST /logs`**: 1回最大50件。`eventType` は measurement_spec 2.1 の一覧のみ受け付け、他は `VALIDATION_ERROR`。応答は `202`。
6. **運営用API**:
   - `GET /admin/submissions?status=` → `data: Submission[]`(連絡先を含む。運営確認用)
   - `POST /admin/submissions/{id}/approve`(任意で `businessId` / `businessName` / `latitude`・`longitude`)→ `data: { submissionId, status: "published", eventId, businessId, businessCreated, expiresAt, endDate, endDateClamped, latitude, longitude }`(2026-12-03 変更。`listerCode` は廃止)
   - 事業者・連絡: `GET /admin/businesses`、`POST /admin/businesses/{id}/link-codes`、`DELETE /admin/businesses/{id}/members/{userId}`、`POST /admin/businesses/{id}/revoke`、`GET /admin/requests?status=`、`POST /admin/requests/{id}/approve|reject`(任意で `note`)
   - `GET/POST/PUT/DELETE /admin/source-sites`。POST は `name, url, fetchType, permissionType` 必須。
   - 認証ヘッダ: `X-Admin-Key`。不一致は `403 FORBIDDEN`。
7. **引き継ぎコード形式**(2026-12-03 変更。掲載者コードは廃止): `LINK-XXXX-XXXX`(紛らわしい文字 0/O/1/I を除く英数字)。運営が事業者ごとに発行し、72時間・1回限り。`POST /business-links/redeem` は無効・期限切れ・使用済みを `404 NOT_FOUND`、60分に5回失敗すると `429 RATE_LIMITED`。
8. **ローカル専用**: `PUT /_local/upload/{imageKey}` と `GET /_local/files/{imageKey}`(presign のローカル代替)。本番には存在しない。
9. **予約**: `reservedDate` はイベントの開催日(開催期間内で、曜日ごとの時間がある日、`closedDates` に無い日)かつ `displayDeadline` 以内であること。違反は `400 VALIDATION_ERROR`。`GET /reservations` の各予約に `dayClosed`(予約の後にお休み・取り下げ・掲載期間切れになったら true)。
10. **認証エラー**: トークン不備は `401 UNAUTHORIZED`。掲載管理の API で事業者のメンバーでなければ `403 FORBIDDEN`、他の事業者のイベントは `404 NOT_FOUND`(`X-Lister-Code` は 2026-12-03 に廃止)。

## 7. 非機能要件

| 区分 | 要件 |
|---|---|
| 個人情報 | 氏名・メール・住所(番地)を取得しない。属性は市町村まで。連絡先と属性・ログを結合しない |
| コスト | サーバーレス構成。収集は1日1回。Lambda は VPC 外。Bedrock 不使用。CloudWatch Logs 保持期間は短く(14日)。請求アラート(月$10)を CDK で作成 |
| セキュリティ | HTTPS のみ。S3 は非公開(CloudFront OAC 経由)。運営APIは別鍵。秘密値は環境変数。入力は境界で検証 |
| 保守性 | 1ファイル400行以内、重複クラス禁止、孤立ファイル禁止 |
| 法的 | 封鎖ページはAPI不使用。AI収集イベントは常に出典+注釈。プライバシーポリシー(ドラフト)を設定に置き、「要法務確認」と明記 |

## 8. 受け入れ基準

1. `backend` で `npm run build`(型検査)が通り、`npm run dev` で起動して契約の全エンドポイントがローカルで動く。
2. `app` で `flutter analyze` が警告ゼロ。全ファイル400行以内。
3. ローカルAPIに対して、ゲスト発行 → 検索 → 予約 → 来訪記録 → 掲載申請 → 運営承認 → 掲載管理(日程の変更・運営への連絡)の一連が通る(2026-12-03 変更。旧: コード検証 → 掲載編集)。
4. 重複予約が `409 DUPLICATE_RESERVATION`、必須欠落が `400 VALIDATION_ERROR`、無効トークンが `401` になる。
5. 電話番号は `phonePublishAllowed=false` の公開イベントとログに現れない。
6. `infra` の `cdk synth` が通る(デプロイはユーザー作業)。
7. 収集の検証ロジック(日付・過去日・定例語・確信度・重複・必須項目)を、Gemini を呼ばずに確認できる。

## 9. 実装できないこと・要ユーザー作業

- Gemini の実呼び出し検証(APIキーが必要)。
- Google Maps の実表示(APIキーが必要)。
- AWS へのデプロイ(SES のメール認証を含む)。
- ブラウザ上での全画面の目視確認(ホーム画面のみ確認済み)。Safari / Firefox / スマホブラウザでの動作。
- 収集元サイトの登録(許諾確認は運営作業)。

---

## 10. 実装で確定した補足(2026-11-09 実装完了時点)

契約・仕様に明記が無く、実装で決めた事項。変更する場合はここを更新する。

| # | 事項 |
|---|---|
| 1 | `POST /uploads/presign` は任意の `contentLength`(1〜5MB)を受け付け、渡された場合のみ署名条件にする。画像形式は jpeg / png / webp |
| 2 | `POST /admin/submissions/{id}/approve` は任意の `latitude` / `longitude`(愛媛県の範囲内、両方指定のみ)を受け付ける。無ければ Google Geocoding(無ければ国土地理院)で補完し、失敗しても承認は成功(座標は null)。応答 `data` に `latitude` / `longitude` を含む |
| 3 | 承認では常にコードを発行する(`issueCode` は参照しない。2026-12-03 にコードは廃止、No.38)。承認後のイベントの `category` は `other` |
| 4 | カテゴリ値: festival / exhibition / experience / market / performance / workshop / nature / food / sports / other。年代: 10s〜50s, 60s+。子の年齢帯: 0-3, 4-6, 7-12, 13-18。市町村は愛媛県の20市町の識別子(`backend/src/core/constants.ts`) |
| 5 | 収集の定例語チェックはタイトルに「時間・受付・窓口・毎週・随時・平日・営業・開館」等を含むものを除外する。正当なタイトルが落ちる場合があるため、実験中に収集ログで確認して調整する |
| 6 | iCal の `RRULE` を持つ定例イベントは収集対象外。robots.txt の取得失敗は「取得しない」側に倒す |
| 7 | クラッシュログは端末内のみ(最大20件、サーバー送信なし) |
| 8 | 天気ヒントは今回作らない。共有リンクの受信は 20 を参照(`ehime-navi://` 形式は使わない) |
| 9 | 電話番号はフロントでは申請フォームのメモリ上のみで保持し、ログ・端末保存・属性に残さない。サーバー側もログ payload から禁止キーを除去する |
| 10 | ブラウザ版の差分: LINE / Instagram は Web URL を新しいタブで開く(グループの「LINEを開く」は LINE 公式の `https://line.me/R/nv/chat`。`https://line.me/R/` だけだと LINE アプリがエラーを出すため。Instagram は No.34)。地図は Google Maps JavaScript API を `web/config.js` の `mapsApiKey` で実行時に読み込む(キー空なら案内文)。`config.js` は git に載せず(雛形 `config.example.js`)、AWS ではデプロイ時の `MAPS_API_KEY` から infra が作る。地図上のボタンと描画は `pointer_interceptor` で包む。画像は CloudFront に CORS ヘッダを付けて配信 |
| 11 | 収集の優先度(プロジェクトオーナー提案 2026-11-10): `priority` = top(毎日)/ high(4日に1回)/ standard(週1回、既定)/ low(2週に1回)。EventBridge は毎日起動し、実行時に「前回の収集完了から間隔が過ぎたサイト」だけを、優先度の高い順 → 遅れの大きい順に処理する。失敗・延期したサイトは lastCollectedAt を更新しないので、次回は遅れた分だけ先に回る |
| 12 | Gemini の上限対応: 429 は再試行しない。日次上限(PerDay)または自前の1日の呼び出し上限(`GEMINI_DAILY_BUDGET`、既定18)に当たったら、そのサイトと残りを「延期」にして実行を止める。短時間の上限(rate)はそのサイトだけ延期し、3回続いたら止める。5xx のみ最大2回再試行。呼び出し間隔は最小 `GEMINI_MIN_INTERVAL_MS`(既定3000)。当日(JST)の実行済み呼び出し数を差し引くので、手動の再実行でも日次の枠を超えない。実行時間が9分を超えたら残りを延期 |
| 13 | 延期の記録: `sourceSites.lastResult.status = "deferred"`(理由つき)と、`collectionRuns` の `sitesDeferred` / `deferred[]` / `stoppedReason` / `sitesNotDue` / `callBudget`。延期は失敗(`sitesFailed`)に数えない |
| 14 | 運営API(`/admin/source-sites`)に `priority`(省略時 standard)を追加。一覧の各サイトに `intervalDays` と `suggestedPriority`(実績が3回未満は null。更新率と有益度から算出した目安で、自動では適用しない)が付く |
| 15 | 除外基準に医療・行政サービス(健診・検診・健康診査・予防接種・納税・申請手続)を追加(タイトルで除外、`admin_service`)。子育てサロン・親子教室などの交流・体験は残す |
| 16 | 収集元の登録: `backend/data/source-sites.json`(17件、自治体の公式ドメインのみ)を `npm run register-sites` で登録(同じURLは更新、`enabled` と実績は上書きしない)。観光協会など外部団体の6件は `source-sites.pending.json` に分け、県の許可確認後に移す |
| 17 | 位置情報(2026-11-11 実測): 国土地理院の住所検索は施設名を知らず、未知の名前に県庁の座標、既知の市名に市の中心を返す。そのため国土地理院は『一致した住所が市町村より細かく、場所の文字列に含まれる』結果だけ採用する(フォールバック専用)。主な取得元は No.24 の Google Geocoding |
| 18 | 本文化: 本文の開始行(『本文』『本文ここから』)より前の共通メニューを捨て、AIに渡す上限は20000文字(旧12000文字では宇和島市の本文が全て切れた) |
| 19 | 除外基準に、議会・委員会の日程、入札・公募、職員採用、企業向け・事業者向けを追加 |
| 20 | 共有(S-06): 「LINEで共有」で LINE の共有画面(`https://social-plugins.line.me/lineit/share?url=...&text=...`)を開く。リンクは『今開いているURL + `#/event/{eventId}`』(公開先が決まっていなくても正しく作れる)。リンクで開かれたら、起動画面 → タブシェルの後にそのイベントの詳細へ進む(`via=share`)。起動時のURLは `main()` の先頭で保持する(Flutter が起動後にURLを書き換えるため)。QRも同じリンク。ログ `event_shared`(target = line / copy)を追加。リンクのプレビューはアプリ全体の固定文(OGP)で、イベント名は共有メッセージ側に入れる |
| 21 | おすすめ(D5 の拡張): 属性(興味カテゴリ・子どもの有無と年齢帯・お住まいの市町・年代)と参加履歴(来訪記録・有効な予約)を加点に使う。配点は `backend/src/core/personalization.ts`(合計100: 開催日25・完全度10・掲載8・興味15・子ども12・市町8・履歴18・年代4)。来訪済み・予約中は出さない。応答に `recommendReasons`(最大2つ)を付ける。外部のAIは使わない。配点は暫定 |
| 22 | イベントに `municipality`(市町の識別子)を保存する(収集時は場所または収集元の名前から、承認時は場所から)。判定は場所の文字列からも行う |
| 23 | プライバシーポリシー(ドラフト)に、参加の記録をおすすめに使うこと、LINE共有でリンクとイベント名をLINEに渡すことを追記 |
| 24 | 座標の取得(Google Geocoding): 場所名を整形(括弧内・「周辺」「ほか」「等」「N階」などを除去、「・」「、」は最初の1つ、括弧内の市町名はヒント)し、先頭の結果だけを見る。採用は『施設・公園・自然地物・空港・駅』(establishment / point_of_interest / park / natural_feature / airport / transit_station)、または番地レベル(premise / subpremise / street_address で APPROXIMATE でない)で、愛媛県内、formatted_address に「愛媛県」を含むもの。市区町村・都道府県レベルの結果は採用しない(「見つからない」と同じ扱いで国土地理院にも回さない)。実測では坂の上の雲ミュージアム・道後温泉本館などが ROOFTOP で取れた。曖昧な地名(「〇〇市中心部」「市内各会場」)は付かない
| 25 | Google の規約対応(Geocoding の緯度経度は30日までしか保存できない): `coordsSource`(google / gsi / manual)と `coordsAt` を保存し、google 由来の座標は21日で取り直し、28日で削除する(`place_id` は期限なしで保存可)。API は期限を過ぎた google 座標を null で出力する。運営が指定した座標(manual)と国土地理院(gsi)は期限なし。承認時に運営が座標を指定したら manual、自動取得なら google として保存する。収集の最後に保守処理(`sweepCoordinates`)が毎回走り、`npm run backfill-coordinates` で単独実行もできる
| 26 | 課金・再試行: Google への問い合わせは1回の実行あたり上限(既定100、`GEOCODE_MAX_PER_RUN`)。同じ場所名は1回だけ問い合わせる(結果はキャッシュ)。取得できなかったイベントは `coordsTriedAt` を記録し、7日たつまで試さない(その後は開催前なら再試行する。一時障害での取り逃がし対策)。キーが無効(REQUEST_DENIED など)・上限超過のときは以降 Google を使わない。サーバー用キー(Geocoding のみ)とブラウザ用キー(Maps JavaScript API、リファラ制限)は必ず別にする
| 27 | 地図検索(S-03)の初期表示: 範囲をなぞる前も、座標のある開催前のイベントのピンを愛媛県全体で表示する(最大200件)。なぞったら範囲内のものだけにする。プライバシーポリシー(ドラフト)に、場所名を Google に送ることを追記
| 28 | AWS アカウント(2026-12-01 変更): 県から支給された共用アカウントは、命名・タグ・IAM の制限が強く Cognito なども使えないため使わない。実装期間(約2か月)は、プロジェクトオーナーの個人アカウント(Free プラン。クレジット最長6か月、請求なし)で運用する。AWS の AI サービス(Bedrock など)は使わず、クレジットの消費を抑える。CLI は `aws login --profile ehime-navi`(一時的な認証情報。アクセスキーは作らない)。期間の終わりに、有料プランへ切り替えて続けるか、データを保存して止めるかを決める。仕様書(`specs/`)の「県支給アカウント」の記述は作成時点のまま残す |
| 29 | 日付の扱い(2026-12-01 の指摘で変更): 一覧・日付検索の並び(`sort=startDate`)は「行ける日」の近い順。基準日(日付検索は dateFrom、それ以外は今日)より前に始まった開催中のイベントは基準日扱いにし、同じ日なら開催期間の短い順。おすすめの「開催日の近さ」は、開催中で期間が7日を超えるものを4割にする。日付バッジは、開催中のものは開始日ではなく「開催中 / 〜終了日」を表示する。収集の指示に「展示期間中の講演会・ワークショップは、その催し自体の開催日を使う」を追加 |
| 30 | ゲストのリフレッシュトークンの有効期間は365日(AWS・ローカルとも)。30日では、初回から30日たつと更新できずに別のゲストとして再発行され、入力した属性や予約が見えなくなるため(使っても期限は延びない) |
| 31 | 日時の表示: API の値に時刻が無いもの(AI収集は日付のみ)は、詳細で日付だけを出し「開始・終了の時刻は不明です。主催者へご確認ください」を添える(0:00 と断言しない)。すべてのイベントの詳細に、お出かけ前に主催者へ日時・場所・内容の変更を確認するよう促す注意書きを出す |
| 32 | 共有リンク(2026-12-02 変更): 公開環境の共有リンクは `{アプリのURL}/e/{eventId}`。CloudFront の `/e/*` を API に中継し、`GET /e/{eventId}`(認証なし、公開済みのみ)がイベント名・日付・場所・出典・説明を og タグに入れた HTML を返してから `#/event/{eventId}` へ転送する(5分キャッシュ。見つからなければアプリのトップへ)。値はすべて HTML エスケープする。LINE 共有は、スマホでは LINE 公式の `https://line.me/R/share?text=`(本文とリンクを1通に)、PC では LINE Social Plugins。開発中(localhost)は従来の `#/event/{eventId}` を使う |
| 33 | 地図でルートを見る: イベント詳細の「場所」の下にボタンを置き、Google マップの公式 URL(`https://www.google.com/maps/dir/?api=1&destination=…`)を開く。出発地は指定せず、現在地からのルートを表示させる。目的地は「場所名 + place_id」→「緯度,経度」→「愛媛県 + 場所名」の順で決める。場所も座標も無ければボタンを出さない。そのため API の出力に `placeId` を追加(規約上、期限なしで保存・利用可) |
| 34 | LocaLens(準備中)から Instagram への投稿: ボタンで投稿に載せるイベント(任意)を選ぶ画面を出す。予約中・「行ってきた」のイベントを最上位(記録の新しい順)に、その下に開催中・近日のイベント(50件まで)を並べ、名前・場所でしぼりこめる。選ぶと投稿文(書き出し「行ってきました / 行く予定です / 行ってみたい」、イベント名、日時、場所、任意で説明、ハッシュタグ #えひめファミリーナビ #愛媛イベント #市町名 #子連れお出かけ)を編集でき、「文章をコピーしてInstagramを開く」でクリップボードにコピーして、スマホは `instagram://camera`(新規投稿画面。非公式)、PC は Web 版を開く。Instagram は他アプリからの投稿文の入力を受け付けないため、利用者が貼り付ける。アプリの URL は入れない。`alt_app_launch` に `withEvent` / `postKind` / `eventId` を記録する。API の出力に `municipality` を追加 |
| 35 | イベント詳細の「このイベントを共有」に「Instagramに投稿」を置く(すべてのイベントに共通)。押した時点でそのイベントの投稿文(説明入り。書き出しは行ってきた / 予約中 / それ以外で自動で選ぶ)をコピーし、No.34 と同じ方法で Instagram の投稿画面を開く。イベントを選ぶ画面は挟まない。`event_shared`(target = instagram、postKind)を記録する |
| 36 | 料金帯とおすすめの補助点(2026-12-03。`business_listing_spec_v2.md` 2章): イベントに `priceBand`(free 体験無料 / upTo1000 〜1,000円 / upTo3000 〜3,000円 / over3000 3,000円〜 / unknown 料金不明)を持つ。大人・子ども共通の1人あたりの参加費の目安。申請では unknown 以外から必ず選ぶ。AI 収集のイベントは常に unknown。詳細の「料金」の行に「料金は目安です。参加の前に、主催者へ予約・確認の連絡をしてください」を添える。おすすめでは No.21 の100点とは別に補助点(free 5 / upTo1000 3 / upTo3000 1 / over3000 0 / unknown 2。`backend/src/core/price.ts` の `PRICE_POINTS`)を足す。最大5点で、興味カテゴリの一致(15点)の3分の1。利用者には見せず、おすすめの理由にも出さない |
| 37 | 開催日程(期間・時間・お休み)と開催日の判定(2026-12-03。同 3章): ユーザー掲載の `startDate` / `endDate` は日付だけ。開催時間 `hours`(未定 / 毎日同じ / 曜日ごと。1日2つまで、重ならない、日をまたがない)、お休み `closedDates`、時間の補足 `hoursNote`(60字以内)を持つ。開催日は「期間内」「曜日ごとならその曜日に時間がある」「`closedDates` に無い」のすべてを満たす日。判定は `backend/src/core/schedule.ts`(`isOpenDay` / `nextOpenDay`)にまとめ、予約・「行ける日」順の並び・日付検索・おすすめの開催日の近さで使う。予約のカレンダーはお休みの日を選べない(サーバーも400)。予約の後にお休みになった日は、予約一覧に「この日はお休みになりました」と出す(`dayClosed`)。一覧カードは、今日が期間内で開催日でなければ「本日休み」。祝日の一覧は持たない(休む祝日は `closedDates` に入れる)。AI 収集は日付だけ・時間 unknown のまま。旧い申請画面の申請(日時あり・料金なし)は、承認のときに日付と「毎日同じ時間」に直し、料金帯を unknown にする |
| 38 | 事業者アカウントと権限の判定(2026-12-03。同 4章): 掲載者コード(`listerCodes`・`/lister-codes/verify`・`X-Lister-Code`・S-10)は廃止。運営が申請を承認すると、申請したゲストが事業者(`businesses`)のメンバーになる。承認のボディで `businessId`(既存の事業者に追加)/ `businessName`(新しい事業者の名前)を指定できる。指定が無く、申請者がすでに事業者のメンバーなら、その事業者にする。イベントには `ownerBusinessId` を記録する(API では出さない)。権限の判定はログイン情報のゲストID(JWT の `sub`)だけで行い、アプリが送る値は使わない。メンバーでなければ `403`、他の事業者のイベント・AI 収集のイベント・存在しないイベントは、どれも同じ `404`。アプリは `GET /me/business` が true のときだけ掲載管理タブを出す。スモークテスト(`backend/scripts/smokeBusiness.ts`)で、他の事業者のイベントへの日程の変更・取り下げ・連絡がすべて404になり、一覧や連絡の履歴にも出ないことを確かめる |
| 39 | 掲載者ができること・運営への連絡(2026-12-03。同 5・6章): すぐ反映するのは、開催期間を縮める・開催時間を変える・お休みを足す/外す(`PUT /my-listings/{id}/schedule`)と取り下げ。期間を延ばす・開催日を移す、料金・タイトル・場所・説明・時間の補足の変更は「運営への連絡」の変更の申請(`POST /my-listings/{id}/requests` type=change)で、運営が承認すると反映する。相談(type=consult、1000字以内)も同じ窓口。送ると運営にメールが届き、返事は運営から電話で行う。状態は open(確認中)/ applied(反映済み)/ rejected(見送り)/ answered(回答済み)で、掲載管理で履歴を見られる |
| 40 | 引き継ぎコード(2026-12-03。同 4.4): 端末を増やす・変えるときは、運営が `POST /admin/businesses/{id}/link-codes` で `LINK-XXXX-XXXX`(0/O/1/I を除く)を発行する。72時間・1回限り。設定の「事業者の引き継ぎ」で入力すると、その端末のゲストがメンバーに加わる。ゲストごとに、最初の失敗から60分の間に5回失敗すると、その60分が過ぎるまで429。運営はメンバーを外せる(`DELETE /admin/businesses/{id}/members/{userId}`) |
| 41 | 掲載期間3か月と取り下げ(2026-12-03。同 7章): `expiresAt` = 承認日(JST)+ `LISTING_MAX_DAYS`(既定90。CDK context `listingMaxDays`)。承認のとき終了日が上限を超えていれば上限に縮め(応答 `endDateClamped`)、開始日が上限より後なら400。申請画面に「掲載は承認から3か月まで」と出す。残り14日以内と終了後は、掲載管理に前回の内容を入れた「再申請」(`previousEventId` つき)を置く。期間を過ぎた掲載と取り下げた掲載は非公開にし、データは残す。取り下げは運営にもメールで知らせる |
| 42 | 権限の失効1年と連絡先の削除(2026-12-03。同 4.5): 毎日の収集の後に `businessSweep` が動き、メンバーの `lastSeenAt` の最新から365日を過ぎた事業者は、メンバーを空にして `revoked` にし、連絡先(`contactPhone`)を消す。掲載イベントのデータは残す。収集の Lambda は `businesses` と `guests` を読み書きする |
| 43 | 計測の `isBusiness`(2026-12-03。同 4.6): ログを受け取るとき、送ったゲストが事業者のメンバーなら `isBusiness: true` を付けて保存し、実証実験の集計から外す。ログの種類 `lister_code_registered` は `business_linked`(引き継ぎコードで端末を事業者に加えた)に置き換えた |
| 44 | 運営とのやりとり(2026-12-15。`operator_console_spec_v2.md` 1章): 申請1件ごとに1対1のスレッド(ID は申請の ID、`threadMessages` テーブル)。見られるのは申請したゲストと、承認時の事業者のメンバーだけ(ほかは404)。受付・承認・見送り・変更の申請・反映・見送り・取り下げは自動でスレッドに書く。運営からの返事は電話ではなくスレッドで行う(電話は登録時の本人確認だけ)。申請者・事業者が送れるのは1スレッドで1日30件、1件1000字まで。送ると運営にメールで知らせる |
| 45 | 未読の知らせ方(2026-12-15。同 1.4・C3・C4): メールなどの連絡先は預からず、アプリ内の赤い点だけ。サーバーは申請ごとに最後の運営・システムのメッセージの日時を持ち、端末が保存した「最後に見た日時」と比べる。確認はアプリを開いたとき・「イベント掲載」「掲載管理」タブに切り替えたとき・ほかのアプリから戻ったとき。スレッドを開いている間は10分ごと。リアルタイムにはしない(通信回数と費用を抑えるため) |
| 46 | 申請の見送り(2026-12-15): `POST /admin/submissions/{id}/reject`(理由1〜500字)。理由はスレッドで申請者に届く。見送った申請は承認できない(409)。「イベント掲載」タブの「申請の履歴」に、確認中・掲載中・見送りの状態を出す |
| 47 | 運営の管理画面(2026-12-15。同 3章): リポジトリの `admin/`。このPCの `127.0.0.1` だけで動く Node のサーバーが、`backend/.env.deploy` の運営用 API キーを付けて `/admin/*` を中継する。キーはブラウザに渡さない。起動ごとの合言葉と Host の確認で、ほかのサイトからの操作を拒む。画面は申請・やりとり・変更の申請・事業者・収集の5つ。収集の記録は `GET /admin/collection-runs` |
| 48 | 開催日の決め方(2026-12-15。`business_listing_spec_v2.md` 3.5): 開催期間とは別に、期間中は毎日 / 毎週 / 隔週(開始日の週から2週ごと)/ 毎月第n曜日 / 日付を選ぶ、から選ぶ(`recurrence`)。サーバーが期間・決まり・曜日ごとの時間・お休みから開催日の一覧 `openDates` を作り、予約・検索・並び・おすすめ・「本日休み」はこの一覧で判定する。期間・決まり・時間だけで開催日が無ければ400(お休みで全部休むのは可)。詳細は「隔週土曜(期間)」と「次回 ◯月◯日」、カードの日付の印は「次回 M/d」 |
| 49 | 事前の予約の要否(2026-12-15。同 3.5): 申請で `reservationRequired`(必要 / 不要)を必ず選ぶ。詳細に「予約」の行を出す。AI 収集は null で出さない。掲載者は直接変えられず、変更の申請で変える |
| 50 | 相談の行き先(2026-12-15): 掲載管理の「運営への連絡」は「変更の申請」だけにし、相談・質問は「運営とのやりとり」から送る。サーバーは `type=consult` をスレッドのメッセージにし、変更の申請の一覧に入れない |
| 51 | 事業者の停止と再開(2026-12-15。`operator_console_spec_v2.md` 3.4): 停止は `suspended`(メンバー・データを残す)。掲載はすべて非公開(`businessSuspended`)、掲載管理は403。申請者はやりとりを引き続き見られ、停止・再開の知らせが届く。`/reactivate` で公開に戻す。1年の失効でも掲載を非公開にする |
| 52 | 運営のダッシュボードと利用者の一覧(2026-12-15。同 3.4): `GET /admin/dashboard` が Q1〜Q5 の数字(利用者・日別・属性・予約/来訪・経路別ファネル・人気のイベント・掲載・収集)を、`GET /admin/guests` が匿名のゲストの一覧(ID・作成日時・最終利用・事業者かどうか、属性の要約、予定に入れている数、来訪の記録の数。操作のログは返さない。2026-12-16 に戻した)を返す。事業者のメンバーと isBusiness のログは数えない。集計の開始日(`start`)より前に作られたゲストとその記録も数えない(記録は残す) |
| 53 | 収集元サイトの管理画面(2026-12-15): 管理画面の収集の画面で、追加・有効/無効・優先度・編集・削除ができる。許諾の区分は必須 |
| 54 | 「予約」の言い換え(2026-12-16): アプリの中の予約(行く日を決めてスケジュールに入れる機能)は「予定に入れる」と呼ぶ。ボタンは「予定に入れる」、日を選ぶ画面は「行く日を選ぶ」、取消は「予定から外す」、一覧は「予定の一覧」。主催者への申し込み(「事前の予約」「予約は不要です」「主催者へ予約・確認」)は今まで通り「予約」。API・ログの名前(`reservations`・`reservation_created` など)は変えない |
| 55 | AI 収集の問い合わせ先の電話(2026-12-16): Gemini の抽出に `contactPhone` を足す。日本の電話番号の形(0から始まる10〜11桁)に整えられ、かつ数字がページの本文に実際に書かれている番号だけを保存する(`backend/src/core/phone.ts`)。iCal の値はそのまま使う。一覧のページに無ければ、詳細ページの問合先・申込先の番号を規則で選ぶ(No.59) |
| 56 | 「☎ 確認する」(2026-12-16): イベント詳細で `contactPhone` があるときだけ「確認する」ボタン(電話のアイコン)を出す。スマホは `tel:` で番号の入った電話アプリを開く。パソコンなどは番号と「番号をコピー」のダイアログを出す(ブラウザは `tel:` を開けたかどうかを返さないため)。AI 収集の番号には「電話番号は出典のページから自動で読み取りました。出典のページでもご確認ください」を添える。番号が無ければボタンを出さない。出典のリンクは今まで通り |
| 57 | 事業者のホームページ(2026-12-16。`business_listing_spec_v2.md` 3.6): 申請に任意の `websiteUrl`(http/https、500字以内、ユーザー名・パスワード入りは不可)。空のままでも申請できる。詳細に「ホームページ」の行を出す。掲載後は変更の申請で変える・消す |
| 58 | 主催者への連絡の記録(2026-12-16。`measurement_spec_v2.md` 2.1): 「確認する」とホームページを押すと `organizer_contact`(`eventId`・`method`=phone/website・`via`)を記録する。電話番号と URL はログに入れない。管理画面のダッシュボードの「その他」に方法別の回数を出す |
| 59 | 収集の精度の手直し(2026-12-16。`backend_spec_v2.md` 8.5.7): ①同じサイトの同じ催し(開始日の揺れ・名前の揺れ)は既存を更新し、残りの重複は `duplicateOf` を付けて非公開にする(消さない)。②電話は一覧の本文に無ければ詳細ページ(収集元と同じホスト)の「問合先」「申込先」の番号を規則で選ぶ。代表番号・FAX・一覧にもある番号は使わない。14日に1回、1サイト15件まで。Gemini は呼ばない。③指示文に、更新日を開催日にしない・参加者募集でも開催日があれば抽出・カレンダーの日付の見出し・開催中の催しの開始日の決まりを足す |
| 60 | 中止・掲載の終了の非公開(2026-12-16。`backend_spec_v2.md` 8.5.7): AI 収集のイベントで、出典に中止・延期の告知があるか、出典から消えたものは `sourceHidden`(cancelled / removed)を付けて一覧・詳細・おすすめ・共有ページ・予定に入れる操作から隠す(消さない)。判定: ①Gemini の `cancelled`、または名前に「中止」「延期」(「雨天中止」「中止の場合は」のような条件つきは除く) ②今回 AI が返さなかったイベントは、一覧の同じ行に中止・延期があれば中止、名前が無ければ詳細ページを見て、404/410 なら掲載の終了・見出しに中止・延期があれば中止。詳細ページがあれば残す(お知らせから押し出されただけのため) ③一度に半分を超えるイベントが消えたときは、ページの作りが変わったとみなして隠さない。中止は戻さない。掲載の終了は出典にまた載れば戻す。詳細ページは開催14日前からは2日ごと、それ以外は14日ごとに見直す。Gemini は追加で呼ばない |
| 61 | 予定に入れたイベントの中止の知らせ(2026-12-16): `GET /reservations` に `eventNotice`(cancelled / ended / null)を足す。予定の一覧に「このイベントは中止(または延期)になりました」「このイベントの掲載は終わりました。主催者にご確認ください」を出す(お休みの案内より優先) |
| 62 | 自動バックアップ(2026-12-16): DynamoDB の全テーブルで PITR(35日前までの任意の時点に戻せる)を有効にする。費用は保存量に比例し、今の量では月1円未満。月の予算アラート(10USD、実績・予測)で見張る。砥部町のカレンダーは、本文が取れず催しも無いため収集を止めた |
