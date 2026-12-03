# えひめファミリーナビ v2 バックエンド

TypeScript (ESM, Node 22 以上)。業務ロジック(`src/core`)は `Table` / `AuthProvider` / `StoragePort` / `Mailer` のインターフェースにだけ依存し、ローカル(JSONファイル)と AWS(DynamoDB / Cognito / S3 / SES)はアダプタ違いで同じ `handle(request, deps)` を呼ぶ。仕様の正本は [`../docs/requirements.md`](../docs/requirements.md)、契約は [`../docs/specs/api_contract_v2.md`](../docs/specs/api_contract_v2.md)。

## 起動

```powershell
npm install
npm run build        # 型検査のみ(tsc --noEmit)
npm run seed         # サンプルイベント12件 + 収集元サイト1件(無効)を .local-data に投入
$env:ADMIN_API_KEY = 'dev-admin-key'   # 管理APIを使うとき。未設定だと /admin/* は全て 403
npm run dev          # http://localhost:3000
```

`.env` があれば `--env-file-if-exists` で読み込む(`.env.example` を参考に)。データは `.local-data/`(git管理外)。

## スクリプト

| コマンド | 内容 |
|---|---|
| `npm run build` | 型検査 |
| `npm run dev` | ローカルAPIサーバー(PORT 既定 3000) |
| `npm run seed` | サンプルデータ投入(架空のイベント。文面に「サンプル」と明記。何度でも実行可) |
| `npm run smoke` | サーバー起動中に全フローを確認。サーバーと同じ `ADMIN_API_KEY` と `GEOCODE_DISABLED=1` を環境変数で渡す(サーバーも `GEOCODE_DISABLED=1` で起動) |
| `npm run check-validation` | 収集の検証ロジックと承認時の座標付与を Gemini・外部通信なしで確認 |
| `npm run collect-local` | `.local-data` に対して収集を1回実行(`GEMINI_API_KEY` が必要) |
| `npm run bundle` | `dist/api.js`, `dist/collect.js` を出力(Lambda 用 CJS。AWS SDK を含む) |

## 環境変数

| 変数 | 用途 |
|---|---|
| `TABLE_PREFIX` | DynamoDB テーブル名の接頭辞 |
| `ASSET_BUCKET` / `ASSET_BASE_URL` | 画像の S3 バケット / 配信URL(`imageUrl = ASSET_BASE_URL + "/" + imageKey`) |
| `COGNITO_USER_POOL_ID` / `COGNITO_CLIENT_ID` | ゲスト発行 |
| `OPERATOR_EMAIL` / `SENDER_EMAIL` | 掲載申請の通知先 / 送信元(SES)。収集時の User-Agent に `OPERATOR_EMAIL` を連絡先として載せる |
| `ADMIN_API_KEY` | `X-Admin-Key` と照合(timingSafeEqual)。未設定なら管理API全拒否 |
| `GEOCODE_DISABLED` | `1` / `true` で座標の取得を無効化(常に座標 null、外部通信なし)。`npm run smoke` はサーバー側にこれを渡して実行する |
| `GEMINI_API_KEY` / `GEMINI_MODEL` | イベント収集(モデル既定 `gemini-3.5-flash-lite`) |
| `GOOGLE_GEOCODING_API_KEY` / `GEOCODE_MAX_PER_RUN` | 場所名から座標を探す Google Geocoding API のキー(**サーバー用**。ブラウザ用の Maps キーとは別)/ 1回の実行での問い合わせ上限(既定100)。キーが無ければ国土地理院だけで探す |
| `STAGE_PREFIX` | API Gateway のステージ名(`/prod` などの接頭辞を除去) |
| `PORT` / `LOCAL_DATA_DIR` / `LOCAL_TOKEN_SECRET` | ローカル専用。シークレット未設定なら `.local-data/token-secret` に1度だけ生成して再利用 |

## AWS 側で必要な設定(infra 向け)

- Lambda ハンドラ: `api.handler`(HTTP API v2 ペイロード)、`collect.handler`(EventBridge Scheduler から1日1回)。VPC には入れない。
- DynamoDB テーブル名は `TABLE_PREFIX` + 下表の名前。キーは文字列型。

  | 名前 | PK | SK |
  |---|---|---|
  | guests | userId | |
  | events | eventId | |
  | reservations | userId | reservationId |
  | visits | userId | visitId |
  | submissions | submissionId | |
  | listerCodes | code | |
  | attributes | userId | |
  | logs | logId | |
  | sourceSites | siteId | |
  | collectionRuns | runId | |

- Cognito: アプリクライアントで `ALLOW_ADMIN_USER_PASSWORD_AUTH` と `ALLOW_REFRESH_TOKEN_AUTH` を有効にする。Lambda に `cognito-idp:AdminCreateUser` / `AdminSetUserPassword` / `AdminInitiateAuth` を許可。HTTP API の JWT Authorizer は `/auth/*` と `/admin/*` を除く。
- S3: Lambda に `s3:PutObject`(`uploads/*`)。アプリが直接 PUT するため、バケットの CORS で PUT と `Content-Type` ヘッダを許可する。署名付きURLには `Content-Type` が含まれるので、アプリは presign 時の `contentType` と同じ値で PUT する。
- SES: 送信元のメール認証、`ses:SendEmail` を許可。

## エンドポイント

認証欄: ○ = `Authorization: Bearer` 必須(無ければ 401)、admin = `X-Admin-Key`(不一致は 403)。

| メソッド | パス | 認証 | 内容 |
|---|---|---|---|
| POST | `/auth/guest` | - | ゲスト発行 |
| POST | `/auth/refresh` | - | アクセストークン再発行 |
| GET | `/events` | ○ | `keyword category dateFrom dateTo bbox sort(startDate/newest) limit cursor` |
| GET | `/events/recommend` | ○ | ルールベース推薦(`limit` 既定10) |
| GET | `/events/{eventId}` | ○ | 詳細 |
| GET/POST | `/reservations` | ○ | 一覧(有効のみ。`month`) / 作成(重複は 409 `DUPLICATE_RESERVATION`) |
| DELETE | `/reservations/{id}` | ○ | キャンセル |
| GET/POST | `/visits` | ○ | 本人の来訪記録 / 登録(同一イベントは既存を 200 で返す) |
| DELETE | `/visits/{id}` | ○ | 取消 |
| POST | `/submissions` | ○ | 掲載申請(保存 + 運営へメール) |
| POST | `/lister-codes/verify` | ○ | 掲載者コード検証 |
| GET | `/my-listings` | ○ + `X-Lister-Code` | 自分の掲載 |
| PUT | `/my-listings/{eventId}` | ○ + `X-Lister-Code` | 編集(title/startDate/endDate/locationName/description のみ) |
| POST | `/uploads/presign` | ○ | 画像アップロードURL |
| PUT | `/attributes` | ○ | 匿名属性(選択式のみ) |
| POST | `/logs` | ○ | 行動ログ(最大50件、202) |
| GET | `/admin/submissions?status=` | admin | 申請一覧(連絡先を含む) |
| POST | `/admin/submissions/{id}/approve` | admin | 承認 + イベント公開 + コード発行 |
| GET/POST | `/admin/source-sites` | admin | 収集元サイト一覧 / 追加 |
| PUT/DELETE | `/admin/source-sites/{siteId}` | admin | 更新 / 削除 |
| PUT | `/_local/upload/{imageKey}` | - | ローカル専用(presign の代替) |
| GET | `/_local/files/{imageKey}` | - | ローカル専用(画像配信) |

## approve の任意パラメータ(座標)

`POST /admin/submissions/{id}/approve` のボディに、任意で `latitude` と `longitude`(数値)を渡せる。承認で作られる `user_submitted` イベントに座標が入り、地図検索(`bbox`)に出る。

| 指定 | 動作 |
|---|---|
| 両方あり | その値を採用(運営が手で指定)。外部通信はしない |
| 片方だけ / 数値でない / 愛媛県の範囲外(lat 32.9〜34.4, lng 132.0〜133.7) | 400 `VALIDATION_ERROR`。申請は `received` のまま、イベントも作られない |
| 両方なし(ボディ省略可) | `locationName` を Google Geocoding(キーが無ければ国土地理院)で引く。見つからない・範囲外・通信エラーでも承認は成功し、座標は null(警告ログのみ) |

レスポンスの `data` に `latitude` / `longitude`(採用値、無ければ null)を含む。承認後の座標の変更手段は無い(`PUT /my-listings` は座標を受け付けない)。

実装は `Deps.geocoder`(`ports/geocoder.ts`)経由で、`core` は外部HTTPを呼ばない。ローカル・Lambda とも `adapters/geocoderFromEnv.ts` が `collector/geocode.ts` を注入する。環境変数 `GEOCODE_DISABLED=1`(または `true`)で常に null を返し、外部通信しない(`npm run smoke` 用。収集側 `collect-local` には効かない)。

## 契約に対する実装上の判断

- `POST /uploads/presign` は任意の `contentLength`(1〜5MB)を受け付け、渡されたときだけ署名条件に含める。S3 の署名付き PUT は「この長さちょうど」しか縛れず、上限だけを署名条件にできないため。省略時はサイズを縛れない。
- AWS 環境の `userId` は Cognito の `sub`(`usr_` 接頭辞なし)。ローカルは `usr_` + 乱数。
- カテゴリは `src/core/constants.ts` の `CATEGORIES`(収集側の `eventType` と共通)。`interestCategories` はこの一覧のみ許可。子の年齢帯は `0-3 / 4-6 / 7-12 / 13-18`。いずれも仕様書に一覧が無いため決めた値。
- 承認(approve)は常にコードを発行し、リクエストの `issueCode` は参照しない。イベントの `category` は `other`。緯度経度は次節のとおり。
- `POST /admin/source-sites` の `enabled` 既定は true。`PUT /my-listings` は編集可能項目以外を無視する(エラーにしない)。
- `GET /reservations` は `active` のみ返す。開催日(`startDate`)が未定のイベントは予約不可(400)。
- 予約の重複判定は読み取り後の書き込みで、DynamoDB の条件付き書き込みは使っていない。同一ユーザーが同時に同じ予約を送ると、まれに二重に入る。
- ローカルの `ConsoleMailer` は連絡先電話番号の行を伏せて出力する(AWS の SES メールには含む)。

## イベント収集

`runCollection` は enabled なサイトを順に処理し、1サイトの失敗は記録して次へ進む。結果は `collectionRuns` と `sourceSites.lastResult / lastCollectedAt / lastContentHash` に残る。

- `permissionType` が `public / permitted / feed` 以外のサイトは取得せず失敗として記録する。
- 取得は 15 秒タイムアウト、robots.txt を尊重(RFC 9309: 4xx は制限なし、5xx・通信失敗は取得しない)。
- 本文(または iCal の解析結果)の sha256 が `lastContentHash` と同じならスキップ。Gemini 呼び出しはその後。
- iCal は AI を使わず直接イベント化する。説明は要約せず先頭120字に切り詰める。`RRULE` を持つ定例イベントは対象外。
- 検証 `validate.ts`: 実在する日付、過去日除外、確信度 0.6 以上、`isEvent=true`、定例語チェック。定例語はタイトルに `時間 受付 窓口 毎週 毎日 毎月 随時 平日 営業 開館 開庁 定休 休館` のどれかがあれば除外し、説明文は「窓口 毎週 毎日 随時 平日 営業 開館 開庁 定休 休館」が2種類以上あるときだけ除外する。そのため「読み聞かせの時間」のようなタイトルの正当なイベントも除外される。
- 既存イベントは title+startDate で重複判定し、AI収集のものだけ更新する(`createdAt` は維持)。ユーザー掲載は上書きしない。
- 位置情報は Google Geocoding で補完し、収集の最後に保守処理(期限切れの削除・取り直し・未取得の補完)を走らせる。詳細は「位置情報について」。

## 未検証

- **Gemini の実呼び出し**: 2026-12-01 から公開環境で毎日実行している。`gemini-3.5-flash` は 2026-12 に応答が2分前後かかってタイムアウトしたため、既定を `gemini-3.5-flash-lite` に変えた(docs/development-log.md 3.11)。無料枠の1日の上限はモデルごとに異なるため、AI Studio のレート制限の画面で確認する。
- **AWS 実環境**: DynamoDB / Cognito / S3 / SES / Lambda アダプタは型検査とバンドルのみ。実際の AWS 呼び出しは一度も実行していない(`lambdaApi` のイベント変換のみ、単体で確認)。
- 国土地理院 API と実在サイトへの取得(robots.txt 取得を含む)は、外部通信を伴うため実行していない。Google Geocoding は 2026-11-11 に実キーで実測した(坂の上の雲ミュージアム・道後温泉本館などは ROOFTOP)。
- `createGeocoder` は通信失敗の null も同一 `locationName` についてキャッシュする。Lambda のウォームな間は、一度失敗した場所名が再試行されない(再試行したい場合は approve に座標を手動指定する)。

## 収集の優先度と Gemini の上限対応

Gemini の無料枠は**1日20リクエスト/モデル**(2026-11 に実機で確認)。全サイトを毎日は回せないため、優先度で間隔を変えます。

| priority | 間隔 | 想定 |
|---|---|---|
| top | 毎日 | 件数が多く更新の速いカレンダー |
| high | 4日に1回 | |
| standard(既定) | 7日に1回 | |
| low | 14日に1回 | 有益度が低めのページ |

- EventBridge は毎日起動し、実行時に「前回の収集完了から間隔が過ぎたサイト」だけを処理します(`src/core/sourcePriority.ts`)。順序は 優先度 → 遅れの大きい順。
- 429 は再試行しません。日次上限・自前の呼び出し上限(`GEMINI_DAILY_BUDGET`、既定18)・時間切れのときは、そのサイトと残りを**延期**(失敗ではない)にして止め、翌日に回します。短時間の上限は、そのサイトだけ延期して続行し、3回続いたら止めます。
- 呼び出しの間隔は `GEMINI_MIN_INTERVAL_MS`(既定3000ms)以上空けます。
- 延期は `GET /admin/source-sites` の `lastResult.status = "deferred"` と、`collectionRuns` の `deferred[]` / `stoppedReason` で確認できます。
- `suggestedPriority` は実績(3回以上)から出す目安です。自動では変えません。変えるときは `PUT /admin/source-sites/{id}` に `priority` を送ります。

```powershell
npm run plan-schedule                   # 17サイトの21日間の見通し(通信なし。最大/平均の呼び出し回数)
npm run register-sites -- --local       # data/source-sites.json をローカルに登録(何度実行しても重複しない)
npm run register-sites -- --api <ApiUrl>   # AWS へ登録(ADMIN_API_KEY が必要)
npm run register-sites -- --local --dry-run   # 登録せず内容だけ確認
npm run check-schedule                  # 優先度・上限対応の検証(通信なし)
```

## 位置情報について

座標は **Google Geocoding API** で探します(キーは `GOOGLE_GEOCODING_API_KEY`)。国土地理院の住所検索は施設名を知らず、未知の名前に県庁の座標を返すため、Google が使えない時だけの厳格なフォールバックです(住所が場所名に含まれ、市町村より細かい結果のみ採用)。

- **採用基準**(`src/collector/geocode.ts`): 先頭の結果だけを見る。施設・公園・自然地物・空港・駅、または番地レベル(APPROXIMATE でない)で、愛媛県内のものだけ採用。市区町村レベルの結果は採用しない。Google が「見つからない/粗い」と答えたら null(国土地理院には回さない)。
- **場所名の整形**: 括弧内・「周辺」「ほか」「等」「N階」などを除き、括弧内や収集元サイト名の市町名をヒントとして先頭に付ける(例: 「松山市道後温泉本館」)。曖昧な場所(「〇〇市中心部」「市内各会場」)は座標なしのまま。
- **保存期間(Google の規約)**: Geocoding の緯度経度は30日までしか保存できない。google 由来の座標は `coordsAt` から21日で取り直し、28日で削除する。`place_id` は残す。API も期限を過ぎた座標は出さない。運営が指定した座標(manual)と国土地理院(gsi)は期限なし。
- **保守**: 収集の最後に `sweepCoordinates` が走る。`npm run backfill-coordinates [-- --max N]` で単独実行できる。取得できなかったイベントは `coordsTriedAt` に記録し、7日たつまで試さない。
- **課金対策**: 1回の実行の問い合わせ上限(既定100、`GEOCODE_MAX_PER_RUN`)、同じ場所名は1回だけ、キー無効・上限超過時は以降 Google を使わない。
- `npm run check-geocode`: 採用基準・整形・保存期間・保守・収集/承認との結合を、外部通信なしで確認する。
- **キーは2つに分ける**: このサーバー用キー(API の制限を Geocoding API だけにする)と、ブラウザ用の Maps JavaScript API キー(`app/web/config.js`、HTTPリファラ制限)。同じキーをブラウザに出すと誰でも使える。

## おすすめ(`GET /events/recommend`)

外部のAIは使わず、説明できるルールと集計だけで順位を付けます(`src/core/personalization.ts`)。同じ入力なら同じ順位になるので、実験の問い Q2(おすすめは有効か)を検証できます。利用者の属性・履歴を外部に送りません。

| 項目 | 配点(合計100) | 内容 |
|---|---|---|
| 開催日の近さ | 25 | 開催中は満点、以降は10日ごとに半減 |
| 情報の完全度 | 10 | full=10、partial=3 |
| ユーザー掲載 | 8 | 承認済みの掲載を優遇(Q3) |
| 興味カテゴリ | 15 | 一致=満点、近いテーマ=6割 |
| 子ども | 12 | 年齢帯に合う語=満点、親子向け=6割、体験・教室=25% |
| お住まいの市町 | 8 | 場所・タイトルの市町名、または保存した市町が一致 |
| 参加履歴 | 18 | 来訪(重み3)と有効な予約(重み2)を、半減期60日で集計。履歴に多いテーマに近いほど加点。履歴が少ないうちは割り引く |
| 年代 | 4 | 年代別の傾向の目安(弱い。理由としては見せない) |

- 属性・履歴が無ければ、その項目は加点しません。来訪済み・予約中のイベントは出しません。
- 各イベントに `recommendReasons`(最大2つ。例: 「お子さまの年齢に合いそう」)を付けます。
- 配点と語彙は暫定です。実験のファネル(`via=recommend`)を見て見直します。
- 意味の近さ(埋め込み)を足す場合は、この計算に1項目足す形にできます([開発記録](../docs/development-log.md)の「AIの選択」を参照)。
