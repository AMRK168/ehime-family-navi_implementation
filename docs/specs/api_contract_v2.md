# えひめファミリーナビ v2 — API連携仕様書（フロント・バック契約書）

> バージョン: 1.0.0
> 作成日: 2026-10-29
> 対象: フロント（`screen_spec_v2.md`）とバック（`backend_spec_v2.md`）を繋ぐ「約束事」を定義する。
> 位置づけ: アプリとサーバーのやり取りの**契約書**。両者はこの文書に従って独立に実装する。
> 注記: 実際のURL・認証鍵などの「値」はAWS構築後に判明する。本書では**値は空欄のプレースホルダー**にし、構築後に差し込む。アカウント情報は本書の作成に不要。

---

## 0. 接続方針（最重要・モックを作らない）

前回開発の「Mock実装とAWS実装の二重化 → 一括切替で大量の手戻り」を根絶するため、v2は以下を徹底する。

| 原則 | 内容 |
|---|---|
| 単一実装 | フロントのAPI接続は**実API接続の1本だけ**。Mock版は作らない |
| 切替フラグ廃止 | `enableAws*` のような Mock⇔本番 切替フラグは設けない |
| 開発中の代替 | サーバー未完成の間は、**本契約に従うローカルAPIサーバー**に接続して開発する（モック層をアプリ内に作らない） |
| 本番切替は1箇所 | 接続先は `API_BASE_URL` の設定**1箇所**を差し替えるだけ。接続コードは書き換えない |

```
開発中:  アプリ ──(API_BASE_URL=http://localhost:3000)──▶ ローカルAPIサーバー（本契約準拠）
本番:    アプリ ──(API_BASE_URL=https://xxxxx.execute-api.ap-northeast-1.amazonaws.com/prod)──▶ 本番API
         ↑ 変わるのは API_BASE_URL だけ。コードは不変
```

---

## 1. 共通仕様

### 1.1 ベースURL
- 設定キー: `API_BASE_URL`（アプリの環境設定から読む。コードに直書きしない）
- 開発: `http://localhost:3000`（例。ローカルAPI）
- 本番: `（構築後に差し込む。例: https://<api-id>.execute-api.ap-northeast-1.amazonaws.com/prod）`

### 1.2 認証（ゲストトークン）
- 認証が必要なAPIは、HTTPヘッダに `Authorization: Bearer <accessToken>` を付ける。
- `accessToken` は `POST /auth/guest` または `POST /auth/refresh` で取得し、端末に `flutter_secure_storage` で保存。
- トークン期限切れ（401応答）時は、`POST /auth/refresh` でサイレント再取得し、元のリクエストを1回だけ再試行する。
- refresh も失敗したら、`POST /auth/guest` で新規ゲスト発行にフォールバック。

### 1.3 共通リクエストヘッダ
```
Content-Type: application/json
Authorization: Bearer <accessToken>   # 認証必須APIのみ
```

### 1.4 日時・ID・その他のフォーマット
| 種別 | 形式 | 例 |
|---|---|---|
| 日時（タイムスタンプ） | ISO 8601 / UTC | `2026-11-03T09:00:00Z` |
| 日付のみ | `YYYY-MM-DD` | `2026-11-03` |
| ID | 文字列（UUID等） | `evt_a1b2c3` |
| 金額・ポイント | （v2では非搭載） | — |
| 真偽 | JSON boolean | `true` / `false` |

### 1.5 成功レスポンスの共通形
```json
{
  "data": { /* エンドポイント固有のデータ */ },
  "meta": { "requestId": "req_xxx" }   // 任意。デバッグ用
}
```
- 一覧系は `data` が配列、またはページング付き（1.6）。

### 1.6 ページング（一覧系）
```json
{
  "data": [ /* 配列 */ ],
  "pagination": { "nextCursor": "xxxxx", "hasMore": true }
}
```
- クエリ `?limit=20&cursor=xxxxx`。`nextCursor` を次回の `cursor` に渡す。

### 1.7 エラーレスポンスの共通形
```json
{
  "error": {
    "code": "DUPLICATE_RESERVATION",
    "message": "すでに同じ日に予約があります"
  }
}
```
- HTTPステータス + `error.code`（機械判定用）+ `error.message`（表示用）。
- フロントは `error.code` で分岐し、ユーザーには `message` または画面ごとの定型文を出す。

### 1.8 共通エラーコード
| HTTP | code | 意味 | フロントの挙動 |
|---|---|---|---|
| 400 | `VALIDATION_ERROR` | 入力不正 | 該当項目にエラー表示 |
| 401 | `UNAUTHORIZED` | トークン無効/期限切れ | refresh→再試行。だめなら再発行 |
| 403 | `FORBIDDEN` | 権限なし | 「この操作はできません」 |
| 404 | `NOT_FOUND` | 対象なし | 「見つかりませんでした」 |
| 409 | `CONFLICT` | 競合（重複等） | 個別メッセージ |
| 429 | `RATE_LIMITED` | 頻度超過 | 「時間をおいて再試行」 |
| 500 | `INTERNAL_ERROR` | サーバー内部エラー | 「通信に失敗しました」＋再試行ボタン |
| — | （ネットワーク断） | 通信不可 | オフライン表示＋再試行 |

---

## 2. エンドポイント契約（リクエスト/レスポンス/エラー）

各APIを「認証要否・リクエスト・レスポンス・主なエラー・呼ぶ画面」で定義する。

### 2.1 認証・ゲスト

#### POST /auth/guest （認証不要）
- 役割: 初回ゲスト発行。
- リクエスト: `{}`（ボディ不要。端末識別子を任意で送る場合あり）
- レスポンス `200`:
```json
{ "data": { "userId": "usr_xxx", "accessToken": "xxx", "refreshToken": "xxx", "expiresIn": 3600 } }
```
- 呼ぶ画面: S-00

#### POST /auth/refresh （認証不要・refreshTokenを送る）
- リクエスト: `{ "refreshToken": "xxx" }`
- レスポンス `200`: `{ "data": { "accessToken": "xxx", "expiresIn": 3600 } }`
- エラー: `401 UNAUTHORIZED`（refresh失効 → 新規ゲスト発行へ）

### 2.2 イベント

#### GET /events （認証必要）
- 役割: 条件つきイベント一覧。
- クエリ: `?keyword=&category=&dateFrom=&dateTo=&bbox=&limit=&cursor=`
  - `bbox`（地図範囲）= `minLng,minLat,maxLng,maxLat`（地図検索の矩形。なぞり多角形判定はフロント/サーバーいずれかで）
- レスポンス `200`（ページング）:
```json
{
  "data": [
    {
      "eventId": "evt_xxx", "title": "〇〇まつり", "description": "...",
      "locationName": "松山城", "latitude": 33.84, "longitude": 132.76,
      "startDate": "2026-11-03T09:00:00Z", "endDate": "2026-11-03T17:00:00Z",
      "category": "祭り", "imageUrl": "https://.../a.jpg",
      "source": "ai_collected", "sourceUrl": "https://...", "displayDeadline": "2026-11-03",
      "completeness": "partial", "missingFields": ["description"]
    }
  ],
  "pagination": { "nextCursor": "xxx", "hasMore": true }
}
```
- フィールド補足:
  - `source`: `ai_collected`（AI収集）/ `user_submitted`（ユーザー掲載・運営承認済み）
  - `sourceUrl`: 出典URL。`ai_collected` では**必ず入る**（アプリは出典リンクとAI注釈を常時表示）
  - `completeness`: `full`/`partial`。アプリは欠けた項目を「—」表示するためだけに使う（リンク・注釈の出し分けには使わない）
  - `missingFields`: 欠けている項目名（`partial` の場合）
  - 追加（2026-12-03。`business_listing_spec_v2.md` 2・3章）:
    - `priceBand`: `free` / `upTo1000` / `upTo3000` / `over3000` / `unknown`（1人あたりの参加費の目安。AI収集は常に `unknown`）
    - `hours`: `{ "mode": "unknown" }` / `{ "mode": "daily", "slots": [{ "open": "10:00", "close": "17:00" }] }` / `{ "mode": "weekly", "days": { "sun": [...], …, "sat": [...] } }`（1日2つまで。空の配列はその曜日が休み）
    - `closedDates`: 期間内のお休みの日（`YYYY-MM-DD[]`）
    - `hoursNote`: 時間の補足（60字以内。無ければ null）
    - ユーザー掲載の `startDate` / `endDate` は日付のみ（`YYYY-MM-DD`）
- 呼ぶ画面: S-01〜S-05

#### GET /events/{eventId} （認証必要）
- レスポンス `200`: `{ "data": { /* 上記Event + 詳細フィールド（source/sourceUrl/completeness/missingFields を含む）*/ } }`
- エラー: `404 NOT_FOUND`
- 呼ぶ画面: S-06（`ai_collected` なら出典リンク＋AI注釈を常時表示）

#### GET /events/recommend （認証必要）
- 役割: AI推薦イベント。
- クエリ: `?limit=`
- レスポンス `200`: `{ "data": [ /* Event配列 */ ] }`
- 注: 推薦に個人情報は使わない。
- 呼ぶ画面: S-01, S-04

### 2.3 予約

#### GET /reservations （認証必要）
- 役割: 自分の予約一覧。
- クエリ（任意）: `?month=YYYY-MM`
- レスポンス `200`:
```json
{ "data": [
  { "reservationId": "rsv_xxx", "eventId": "evt_xxx", "eventTitle": "〇〇まつり",
    "reservedDate": "2026-11-03", "status": "active", "createdAt": "2026-10-29T..." }
] }
```
- 追加（2026-12-03）: 各予約に `dayClosed`（予約の後にその日がお休みになった・掲載が取り下げられた・掲載期間が終わったとき `true`）。
- 呼ぶ画面: S-07, S-08

#### POST /reservations （認証必要）
- リクエスト: `{ "eventId": "evt_xxx", "reservedDate": "2026-11-03" }`
- レスポンス `201`: `{ "data": { "reservationId": "rsv_xxx", "status": "active" } }`
- エラー: `409 DUPLICATE_RESERVATION`（同一ユーザー×イベント×日の重複）→ 「すでに予約済みです」、`400 VALIDATION_ERROR`（開催日でない日。お休みの日を含む）
- 呼ぶ画面: S-06（予約後、S-07カレンダーに自動反映）

#### DELETE /reservations/{reservationId} （認証必要）
- レスポンス `200`: `{ "data": { "reservationId": "rsv_xxx", "status": "cancelled" } }`
- エラー: `404 NOT_FOUND`
- 呼ぶ画面: S-08

### 2.3b 来訪記録（本人のみ・非公開）

> 「行ってきた」の記録。**本人のみの非公開データ**。他ユーザーに表示するAPIは設けない（SNS/口コミ化を避ける）。

#### POST /visits （認証必要）
- 役割: 来訪記録を登録。
- リクエスト: `{ "eventId": "evt_xxx", "via": "recommend" }`
- レスポンス `201`: `{ "data": { "visitId": "vst_xxx", "eventId": "evt_xxx" } }`
- 呼ぶ画面: S-06

#### GET /visits （認証必要）
- 役割: 自分の来訪記録一覧（本人のみ）。
- レスポンス `200`: `{ "data": [ { "visitId": "vst_xxx", "eventId": "evt_xxx", "visitedAt": "..." } ] }`
- 呼ぶ画面: S-06（既に記録済みか判定）

#### DELETE /visits/{visitId} （認証必要）
- 役割: 来訪記録の取消。
- レスポンス `200`: `{ "data": { "visitId": "vst_xxx", "status": "removed" } }`
- 呼ぶ画面: S-06

### 2.4 掲載申請・承認

#### POST /submissions （認証必要）
- 役割: イベント掲載申請。保存＋運営へメール通知（サーバー側でSES送信）。
- リクエスト:
```json
{
  "eventDraft": { "title": "...", "startDate": "...", "endDate": "...",
                  "locationName": "...", "description": "...", "imageKey": "uploads/xxx.jpg" },
  "applicantContact": "089-xxx-xxxx",
  "phonePublishAllowed": false
}
```
- レスポンス `201`: `{ "data": { "submissionId": "sub_xxx", "status": "received" } }`
- エラー: `400 VALIDATION_ERROR`（必須項目欠落。連絡先電話番号・掲載可否は必須）
- 変更（2026-12-03。`business_listing_spec_v2.md`）: `eventDraft` の `startDate` / `endDate` は `YYYY-MM-DD` のみ（`endDate` 省略時は `startDate`）。`priceBand`（`free` / `upTo1000` / `upTo3000` / `over3000`）は必須。任意で `hours`・`closedDates`（期間内の日付）・`hoursNote`（60字以内）。再申請はボディに任意の `previousEventId`（自分の事業者のイベントのときだけ記録する）。
- 呼ぶ画面: S-09

#### POST /lister-codes/verify （廃止 2026-12-03）
- 掲載者コードは廃止した。承認で申請したゲストに事業者の権限が付く。端末を増やすときは `POST /business-links/redeem`。詳細は `business_listing_spec_v2.md` 4章。

#### PUT /my-listings/{eventId} （廃止 2026-12-03）
- 項目を問わない編集は廃止した。日程は `PUT /my-listings/{eventId}/schedule`、それ以外は `POST /my-listings/{eventId}/requests`（変更の申請）。詳細は `business_listing_spec_v2.md` 5・6章。`X-Lister-Code` ヘッダーも廃止。

### 2.4b 事業者・掲載管理（2026-12-03〜）

> 詳細は `business_listing_spec_v2.md`。権限はログイン情報のゲストIDだけで判定する。事業者のメンバーでなければ `403 FORBIDDEN`。他の事業者のイベント・AI収集のイベント・存在しないイベントは、どれも同じ `404 NOT_FOUND`。

| メソッド | パス | リクエスト | レスポンス | 主なエラー | 呼ぶ画面 |
|---|---|---|---|---|---|
| GET | /me/business | — | `{ isBusiness }` | — | 起動時（掲載管理タブの出し分け） |
| POST | /business-links/redeem | `{ "code": "LINK-XXXX-XXXX" }` | `{ isBusiness: true }` | `404`（無効・期限切れ・使用済み）、`429 RATE_LIMITED`（60分に5回失敗） | S-14 |
| GET | /my-listings | — | 自分の事業者のイベント（Event + `submissionStatus`（`published` / `withdrawn`）・`approvedAt`・`expiresAt`・`expired`） | `403` | S-11 |
| PUT | /my-listings/{eventId}/schedule | `{ startDate?, endDate?, hours?, closedDates? }`（期間は縮めるだけ） | 更新後のEvent | `400`（期間を延ばす・移す）、`409`（取り下げ済み・日程以外の項目）、`403`、`404` | S-11 |
| POST | /my-listings/{eventId}/withdraw | — | 取り下げ後のEvent（すぐ非公開。運営にメール） | `403`、`404` | S-11 |
| POST | /my-listings/{eventId}/requests | `{ type: "change", changes, message? }` または `{ type: "consult", message }`（1000字以内） | `201` 連絡（`requestId, eventId, type, changes, message, status, createdAt, resolvedAt, operatorNote`） | `400`、`403`、`404` | S-11 |
| GET | /my-listings/requests | `?eventId=`（任意） | 自分の事業者の連絡（新しい順） | `403` | S-11 |

- `changes` に指定できる項目: `title`・`locationName`・`description`・`priceBand`・`hoursNote`・`startDate`・`endDate`（1つ以上）。
- 連絡の `status`: `open`（確認中）/ `applied`（反映済み）/ `rejected`（見送り）/ `answered`（回答済み）。

### 2.5 画像アップロード（掲載申請の添付用）

#### POST /uploads/presign （認証必要）
- 役割: S3への直接アップロード用の署名付きURLを取得（Lambdaを経由せず大きなファイルを直接S3へ）。
- リクエスト: `{ "contentType": "image/jpeg" }`
- レスポンス `200`: `{ "data": { "uploadUrl": "https://s3...", "imageKey": "uploads/xxx.jpg" } }`
- フロント: `uploadUrl` へ画像をPUT → 得た `imageKey` を `/submissions` の `eventDraft.imageKey` に渡す
- 呼ぶ画面: S-09

### 2.6 属性・計測

#### PUT /attributes （認証必要・任意）
- 役割: 匿名属性の保存。
- リクエスト:
```json
{ "familyComposition": { "adults": 2, "children": 2, "childAgeBands": ["0-3","7-12"] },
  "ageBand": "30s", "municipality": "matsuyama", "interestCategories": ["nature","food"] }
```
- レスポンス `200`: `{ "data": { "saved": true } }`
- 注: すべて任意。選択式。市町村まで（番地なし）。**掲載申請の連絡先と結合しない**。
- 呼ぶ画面: S-15

#### POST /logs （認証必要）
- 役割: 行動ログ記録（計測）。1件または複数まとめ送り可。
- リクエスト:
```json
{ "events": [
  { "eventType": "event_view", "payload": { "eventId": "evt_xxx", "via": "recommend" },
    "clientTime": "2026-10-29T12:00:00Z" }
] }
```
- レスポンス `202`: `{ "data": { "accepted": 1 } }`
- 注: 失敗してもユーザー操作は止めない（送信失敗は握りつぶしてリトライキューへ）。詳細は `measurement_spec_v2.md`。
- 呼ぶ画面: 全画面

### 2.7 運営用（S-09b・認証は運営専用資格情報）

> 一般ゲストトークンでは叩けない。運営専用の認証（別キー等）で保護する。

| メソッド | パス | リクエスト | レスポンス |
|---|---|---|---|
| GET | /admin/submissions | `?status=received` | 申請一覧 |
| POST | /admin/submissions/{id}/approve | 任意 `{ businessId?, businessName?, latitude?, longitude? }`（2026-12-03 変更。`issueCode` は廃止） | 承認＋公開（phonePublishAllowed反映）＋申請したゲストに事業者の権限。`{ submissionId, status, eventId, businessId, businessCreated, expiresAt, endDate, endDateClamped, latitude, longitude }`。開始日が掲載期間の上限より後なら `400` |
| GET | /admin/businesses | — | 事業者一覧（連絡先・メンバー・イベントID） |
| POST | /admin/businesses/{id}/link-codes | — | `201` 引き継ぎコード `{ code, businessId, expiresAt }`（`LINK-XXXX-XXXX`、72時間・1回限り） |
| DELETE | /admin/businesses/{id}/members/{userId} | — | メンバー（端末）を外す |
| POST | /admin/businesses/{id}/revoke | — | 事業者を停止（メンバーを空にする。掲載データは残す） |
| GET | /admin/requests | `?status=open\|applied\|rejected\|answered` | 掲載者からの連絡の一覧 |
| POST | /admin/requests/{id}/approve | 任意 `{ note }` | 変更の申請はイベントに反映して `applied`、相談は `answered`。処理済みは `409` |
| POST | /admin/requests/{id}/reject | 任意 `{ note }` | `rejected` |
| GET | /admin/source-sites | — | 収集元サイト一覧 |
| POST | /admin/source-sites | `{ name, url, fetchType, permissionType, permissionNote }` | 追加 |
| PUT | /admin/source-sites/{siteId} | 同上部分更新 | 更新 |
| DELETE | /admin/source-sites/{siteId} | — | 削除 |

---

## 3. 画面 × API 呼び出しマップ

| 画面 | タイミング | 呼ぶAPI |
|---|---|---|
| S-00 起動 | 起動時 | POST /auth/guest または POST /auth/refresh |
| S-01 ホーム | 表示時 | GET /events/recommend, GET /events（新着） |
| S-02 キーワード検索 | 検索時 | GET /events?keyword= |
| S-03 地図検索 | 範囲確定時 | GET /events?bbox= |
| S-04 おすすめ検索 | 表示時 | GET /events/recommend |
| S-05 日付検索 | 日付確定時 | GET /events?dateFrom=&dateTo= |
| S-06 イベント詳細 | 表示/予約/来訪時 | GET /events/{id}, POST /reservations, GET /visits, POST /visits, DELETE /visits/{id} |
| S-07 スケジュール | 表示時 | GET /reservations?month= |
| S-08 予約一覧 | 表示/取消時 | GET /reservations, DELETE /reservations/{id} |
| S-09 掲載申請 | 画像添付/申請時 | POST /uploads/presign, POST /submissions |
| S-10 コード登録 | — | （廃止 2026-12-03） |
| S-11 掲載管理 | 表示/変更/連絡時 | GET /me/business（タブの出し分け）, GET /my-listings, PUT /my-listings/{id}/schedule, POST /my-listings/{id}/withdraw, POST /my-listings/{id}/requests, GET /my-listings/requests |
| S-12/S-13 封鎖ページ | — | **APIなし**（LINE/Instagram起動のみ） |
| S-14 設定 | 事業者の引き継ぎ | （ローカル設定中心。必要時 PUT /attributes）, POST /business-links/redeem |
| S-15 利用者属性 | 保存時 | PUT /attributes |
| 全画面 | 操作時 | POST /logs（計測） |

> S-12/S-13（封鎖ページ）は**サーバーAPIを一切呼ばない**。これが「バックエンド機構を持たない封鎖」の担保になる（法的安全性）。

---

## 4. フロント実装の約束（接続の一本化）

| 約束 | 内容 |
|---|---|
| APIクライアントは1箇所 | Dioのインスタンスを単一生成し、`API_BASE_URL`・認証ヘッダ・エラーハンドリングを集約。各画面は直接URLを組み立てない |
| トークン自動付与・自動更新 | インターセプタで `Authorization` 付与と401時のrefresh→再試行を共通化（各画面に書かない） |
| エラーは共通ハンドラ | `error.code` を共通処理し、画面は「どのcodeで何を表示するか」だけ指定 |
| モデルは契約準拠 | 本書のレスポンス形に対応するデータモデルを定義。サーバー項目名と1対1対応 |
| モックを作らない | 上記0の方針。接続先はURL差し替えのみ |

---

## 5. 未確定（構築後に差し込む値）

| 項目 | 状態 |
|---|---|
| 本番 `API_BASE_URL` | AWS構築後に判明（API GatewayのURL） |
| 認証の具体方式 | Cognitoのトークン形式に合わせて 1.2 を確定（構築後） |
| 運営用APIの認証方式 | 専用キー/IAM等。構築時に決定 |
| 画像アップロードの詳細 | 署名付きURL方式で確定（2.5）。S3バケット名は構築後 |

---

*本書は `screen_spec_v2.md`（フロント）と `backend_spec_v2.md`（バック）を繋ぐ契約。3者で整合を保つ。計測の詳細は `measurement_spec_v2.md`（予定）。*
