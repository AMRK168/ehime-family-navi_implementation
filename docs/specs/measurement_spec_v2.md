# えひめファミリーナビ v2 — 計測・分析仕様書

> バージョン: 1.0.0
> 作成日: 2026-10-29
> 位置づけ: 実証実験の「**検証**」を成立させる設計。何を記録し、どの指標で評価するかを定義する。
> 前提: ログ送信APIは `POST /logs`（`api_contract_v2.md` 2.6）、保存先は DynamoDB `ActivityLogs`（`backend_spec_v2.md` 3.8）。
> 原則: **機能は削っても計測は削らない。** 個人を特定する値は記録しない（匿名ゲストIDのみ）。

---

## 0. なぜ計測が最優先級なのか

実証実験の目的は「製品を作ること」ではなく「検証すること」。計測が無ければ、アプリが動いても**何も検証できず実験が失敗**する。本書は「実験が答えるべき問い」を、記録すべきログと分析指標に落とし込む。

---

## 1. 検証したい問い（これまでの合意）

| # | 検証仮説（問い） | 概要 |
|---|---|---|
| Q1 | **どんな層が使うか**（利用層把握） | 年代・家族構成・市町村の分布。どの層に届いたか |
| Q2 | **AI推薦は有効か** | 推薦経由の閲覧・予約が、非推薦経由より多い/質が高いか |
| Q3 | **ユーザーは自分でイベントを掲載するか** | 掲載申請がどれだけ発生し、承認・公開に至るか |
| Q4 | **継続利用されるか** | 再訪率・予約からの行動継続。スケジュールが来訪動機になるか |
| Q5 | **イベント収集は機能しているか** | 毎日の収集で十分な数・鮮度のイベントが供給されるか |

> Q1〜Q4 はアプリの行動ログ（本書2章）、Q5 は収集処理のログ（本書5章）で測る。

---

## 2. 記録するイベント（行動ログ）

`POST /logs` で送る。各ログは `{ eventType, payload, clientTime }`。`userId` はサーバーがトークンから付与（クライアントは送らない）。

### 2.1 ログ一覧

| eventType | 発生タイミング | payload（主な項目） | 紐づく問い |
|---|---|---|---|
| `app_open` | アプリ起動・フォアグラウンド復帰 | `isColdStart`（初回起動か） | Q4 |
| `screen_view` | 各画面表示 | `screen`（S-01等の画面ID） | Q1,Q4 |
| `event_impression` | イベントカードが画面に表示された | `eventId`, `via`（`recommend`/`keyword`/`map`/`date`/`list`/`home_new`） | Q2 |
| `event_tap` | イベントカードをタップ | `eventId`, `via` | Q2 |
| `event_detail_view` | イベント詳細を開いた | `eventId`, `via` | Q2 |
| `search_performed` | 検索を実行 | `method`（keyword/map/date/recommend）, `hasKeyword`, `resultCount` | Q2 |
| `reservation_created` | 予約成立 | `eventId`, `via`, `reservedDate` | Q2,Q4 |
| `reservation_cancelled` | 予約取消 | `eventId` | Q4 |
| `visit_recorded` | 「行ってきた」を記録（本人のみ・非公開） | `eventId`, `via` | Q2,Q4（来訪の確実性） |
| `visit_cancelled` | 来訪記録を取消 | `eventId` | Q4 |
| `schedule_opened` | スケジュールタブ表示 | `reservationCount` | Q4 |
| `submission_started` | 掲載申請フォームを開いた | — | Q3 |
| `submission_completed` | 掲載申請を送信 | `hasImage`, `phonePublishAllowed` | Q3 |
| `business_linked` | 引き継ぎコードで端末を事業者に加えた（2026-12-03 追加。旧 `lister_code_registered` は廃止） | — | Q3 |
| `listing_edited` | 掲載者が日程・お休みを変更した（2026-12-03 から。旧: 掲載イベントを編集） | `eventId` | Q3 |
| `attribute_set` | 利用者属性を保存 | `ageBand`, `municipality`, `familyShape`（人数構成の型）, `interestCount` | Q1 |
| `locked_page_view` | 封鎖ページ表示 | `page`（group/localens） | Q1（ニーズ把握） |
| `alt_app_launch` | LINE/Instagram起動ボタン押下 | `target`（line/instagram）。instagram は投稿画面を開いたときに `withEvent`（イベントを載せたか）、`postKind`（visited/planned/wish）、`eventId` も記録（2026-12-02 追加） | Q1（代替ニーズの強さ） |
| `organizer_contact` | イベント詳細の「☎ 確認する」かホームページを押した（2026-12-16 追加） | `eventId`, `method`（phone/website）, `via`。電話番号・URL は入れない | Q2（予定に入れたあと主催者に連絡しようとしたか） |

> **事業者のログ（2026-12-03 追加）**: 送ったゲストが事業者のメンバーなら、サーバーが `isBusiness: true` を付けて保存する。事業者は自分の掲載を確認するために操作するので、実証実験の分析（Q1〜Q4）では `isBusiness: true` のログを外す（`business_listing_spec_v2.md` 4.6）。

### 2.2 `via`（経由）の重要性

Q2（AI推薦は有効か）を測る鍵は、イベントに触れた**経路**を全ログに刻むこと。`event_impression`→`event_tap`→`event_detail_view`→`reservation_created` の各段で `via` を一貫して記録することで、「推薦経由」と「検索経由」のファネル（表示→タップ→詳細→予約の転換率）を比較できる。

### 2.3 記録しないもの（個人情報保護）

- 氏名・メール・電話番号・番地・緯度経度などの個人特定情報は **payload に入れない**。
- `userId` は匿名ゲストID。属性ログ（`attribute_set`）も「市町村・年代・人数の型」までで、自由記述は記録しない。
- 掲載申請の連絡先（電話番号）は**ログに流さない**（申請本体=EventSubmissionsにのみ保存。計測とは分離）。

---

## 3. クライアント実装の約束

| 約束 | 内容 |
|---|---|
| 送信の集約 | ログ送信は1つのサービス（例 `core/analytics/`）に集約。各画面は `log(eventType, payload)` を呼ぶだけ |
| バッチ送信 | 1件ずつでなく数件まとめて `POST /logs`（配列）。通信・コスト削減 |
| 失敗耐性 | 送信失敗でユーザー操作を止めない。失敗分はローカルキューに貯めて次回再送 |
| 二重送信防止 | `event_impression` は同一カード同一表示で1回（スクロールで再表示は別回扱い可、重複排除キー付与） |
| 時刻 | `clientTime` は端末時刻（ISO8601/UTC）。サーバーは受信時刻も別途付与 |

> **補足（SNS封鎖との関係）**: 現行アプリにあった「LocaLens投稿の閲覧数」は、投稿機能（SNS）が存在してこそ意味を持つ指標。Phase 1 では SNS を封鎖しており**投稿そのものが存在しない**ため、投稿閲覧数は計測対象にしない（数えるものが無い）。本書で測るのはあくまでイベント（`event_impression` 等）やアプリ操作のログ。
> なお計測の実装原則として、現行の「クライアントのインメモリで数えて再起動で消える」方式は採らず、**すべてサーバー（ActivityLogs）に集約**する。投稿閲覧数の計測は、SNSを解放する Phase 2 で必要になった時点で定義する。

---

## 4. 分析指標（問いへの答え方）

収集した ActivityLogs を集計して評価する。小規模なら DynamoDB からエクスポート→表計算/簡易スクリプトで足りる。

### Q1: 利用層
- `attribute_set` の分布: 年代別・市町村別・家族構成型別の人数
- `screen_view` のユニークユーザー数（DAU/WAU/MAU相当、匿名ID単位）

### Q2: AI推薦の有効性（最重要）
- **経路別ファネル転換率**: `via` ごとに 表示→タップ→詳細→予約→**来訪** の各転換率
  - 例: 推薦経由の「表示→予約」率 vs 検索経由の「表示→予約」率
  - 例: 推薦経由の「表示→来訪（`visit_recorded`）」率 ← 実際の行動まで繋がったか
- 推薦経由の予約・来訪が全体に占める割合
- 1ユーザーあたり推薦タップ数
- **来訪の確実性指標**: 予約（`reservation_created`）に対する来訪記録（`visit_recorded`）の割合＝「実際に行った人」の推定

### Q3: ユーザー掲載
- `submission_started` → `submission_completed` の完了率（フォーム離脱率）
- 申請総数 / 承認数 / 公開数（承認フローはサーバー側 EventSubmissions.status で集計）
- 承認で事業者になった数（Businesses の件数）と `business_linked` 数（引き継ぎコードで端末を加えた数）。旧 `lister_code_registered`（コード登録した人）は 2026-12-03 に廃止
- 掲載由来イベント（Events.source=user_submitted）の予約獲得数

### Q4: 継続利用
- 再訪率（`app_open` の `isColdStart` と日次ユニーク）
- 予約者の再訪率 vs 非予約者の再訪率
- `schedule_opened` の頻度（スケジュールが来訪動機になっているか）

### Q5: イベント収集の健全性（5章の収集ログで測る）
- 日次の収集成功サイト数 / 失敗サイト数
- 新規取得イベント数・更新数
- 公開中イベントの鮮度（開催日が未来のイベント件数）

---

## 5. 収集処理のログ（バックtoバック・5章）

イベント収集Lambda（`backend_spec_v2.md` 8.5）の実行結果を記録する。保存先はCloudWatch Logs + 集計用に DynamoDB（`CollectionRuns` 等）。

| 項目 | 内容 |
|---|---|
| runId / startedAt / finishedAt | 実行の識別・時刻 |
| sitesProcessed | 処理したサイト数 |
| sitesSucceeded / sitesFailed | 成功/失敗サイト数 |
| eventsAdded / eventsUpdated | 新規追加/更新したイベント数 |
| failures[] | 失敗サイトごとの理由（取得失敗/抽出失敗/検証失敗） |
| geminiCalls | Gemini呼び出し回数（無料枠監視用） |

> 運営はこのログで「どのサイトが壊れているか（URL変更等）」「無料枠に近づいていないか」を把握する。

---

## 6. 計測基盤の選択（コストと手間）

| 方式 | 内容 | 採否 |
|---|---|---|
| **自前（ActivityLogs + POST /logs）** | 本書の方式。DynamoDBに蓄積、エクスポートして分析 | **採用**（コスト最小・データを自分で保有・県アカウント内で完結） |
| Firebase Analytics等の外部SaaS | 導入は簡単だが、データが外部に出る・無料枠や規約の制約 | 不採用（個人情報配慮と自前保有を優先） |

> 将来、分析を楽にしたくなったら ActivityLogs を Athena/QuickSight 等に繋ぐことも可能（Phase 2以降・今は不要）。まずは自前の最小構成で始める。

---

## 7. 実験運用上の注意

- **実験開始前にログが流れているか確認**する（計測が動いていないまま実験を始めると、期間中のデータが丸ごと失われ取り返しがつかない）。
- 実験期間・対象・同意の扱いは別途「実験計画」として整理（本書はシステム側の計測設計に限る）。
- プライバシーポリシーに「匿名の利用ログを取得し、アプリ改善と実証実験の分析に使う」旨を明記する。

---

## 8. 未確定事項

| # | 項目 | 補足 |
|---|---|---|
| 1 | 分析の実施方法 | DynamoDBエクスポート→表計算か、簡易スクリプトか。規模を見て判断 |
| 2 | ログ保持期間 | 実験終了後の保管/削除方針（個人情報は無いが、方針を決める） |
| 3 | `event_impression` の重複排除粒度 | スクロール再表示を同一視するか別回とするか（実装時に確定） |

---

*本書で実証実験に必要な設計が一通り揃う。関連: `screen_spec_v2.md` / `backend_spec_v2.md` / `api_contract_v2.md` / `coding_guidelines_v2.md` / `analysis_as_is.md`。*
