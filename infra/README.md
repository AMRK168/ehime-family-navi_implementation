# えひめファミリーナビ v2 インフラ (AWS CDK / TypeScript)

開発用の個人 AWS アカウント(Free プラン)に、v2 のサーバー側をまとめて作る。仕様は [`../docs/requirements.md`](../docs/requirements.md) と [`../docs/specs/backend_spec_v2.md`](../docs/specs/backend_spec_v2.md)、Lambda のコードは `../backend`。

## 作られるもの

| 区分 | リソース |
|---|---|
| データ | DynamoDB 12テーブル(オンデマンド、PITR 無効)。名前は `ehime-navi-v2-<キー名>`。2026-12-03 に `businesses`・`businessLinks`・`listingRequests` を足し、`listerCodes` の定義をやめた(下の注) |
| 認証 | Cognito ユーザープール(セルフサインアップ無効)+ アプリクライアント(シークレット無し、アクセストークン1時間、リフレッシュ365日) |
| 画像 | S3(非公開)+ CloudFront(OAC、CORSヘッダ付き)。ブラウザ版アプリが署名付きURLで S3 へ直接 PUT、閲覧は CloudFront |
| ブラウザ版アプリ | S3(非公開)+ CloudFront(OAC)。`app/build/web` があれば `cdk deploy` が中身も配信する。出力 `WebAppUrl` が公開URL |
| API | HTTP API(ステージ `prod`)+ JWT Authorizer。`/auth/*` `/admin/*` は認証なし。ブラウザ版のため CORS 許可(オリジン `*`)。スロットリング 20 req/s・バースト 40 |
| 実行 | Lambda 2本(`api` 15秒、`collect` 10分)。Node.js 22 / arm64 / 256MB。**VPC には入れない**。ログ保持14日 |
| 定期実行 | EventBridge Scheduler が毎日 JST 04:00 に `collect` を起動 |
| メール | SES のメールアドレスID(送信元。運営アドレスが別なら運営分も) |
| 請求 | AWS Budgets: 月 $10 を実績・予測で超えたら運営メールへ通知 |

作らないもの: VPC、NAT Gateway、Bedrock、WAF、カスタムドメイン、API のアクセスログ。いずれも固定費や追加課金の原因になるため。

注(2026-12-03): 掲載者コードの廃止(`../docs/specs/business_listing_spec_v2.md` 4.7)で、`listerCodes` テーブルはスタックに定義しなくなった。スタックの削除ポリシーが RETAIN のため、既存の空のテーブル `ehime-navi-v2-listerCodes` は AWS に残る。不要なら手動で削除してよい。収集の Lambda(`collect`)は、権限の失効の処理のため `businesses` と `guests` も読み書きする。API の CORS で許可するヘッダーは Authorization / Content-Type だけになった。

## 前提

- Node.js 22 以上、AWS CLI v2。
- 管理者用の IAM ユーザー(MFA 付き、`AdministratorAccess` と `SignInLocalDevelopmentAccess`)でコンソールにログインし、`aws login --profile ehime-navi` で CLI にログイン済み。**アクセスキーは作らない**(`aws login` は最長12時間の一時的な認証情報)。
- コマンドには必ず `--profile ehime-navi` を付ける。付け忘れると `default` プロファイルの別アカウントに作ってしまう。デプロイ前に次でアカウントを確認する。

```powershell
aws sts get-caller-identity --profile ehime-navi
```

## 手順

### いつもの手順(2026-12 時点)

秘密値は `backend/.env.deploy`(git の対象外)に置き、`cdk-with-env.ps1` が環境変数にして CDK を実行する。リージョンは `.env.deploy` の `DEPLOY_REGION`(今は `ap-southeast-2`)。

```powershell
aws login --profile ehime-navi                 # 最長12時間有効
cd infra
npm run build:backend                          # backend を変えたとき
.\cdk-with-env.ps1 diff                        # 変更点の確認
.\cdk-with-env.ps1 deploy --require-approval never --outputs-file cdk-outputs.json
```

リージョンについて: 新しい登録方式(Sign up for AWS (new))のアカウントは、住所の国でリージョンが1つに決まる(日本は `ap-southeast-2` シドニー)。東京を使うには有料プランへの切り替えとアドバンスド機能の有効化(取り消し不可)が要るため、シドニーで運用している。リージョンは `-c region=...`、環境変数 `DEPLOY_REGION`、プロファイルのリージョンの順で決まる(`lib/config.ts` の `resolveRegion`)。

### 初めて作るときの手順(参考)

```powershell
cd infra

# 1. 依存関係(backend 側も未導入なら先に: npm --prefix ..\backend install)
npm install

# 2. backend を Lambda 用にバンドル(backend\dist\api.js, collect.js を作る)
npm run build:backend

# 3. 初回だけ。CDK の置き場(S3 など)をアカウントに作る
npx cdk bootstrap --profile ehime-navi

# 4. デプロイ(値の渡し方は次節)
npx cdk deploy --profile ehime-navi
```

`npm run synth` と `npm run deploy` は実行前に `build:backend` を自動で走らせる。`npx cdk ...` を直接使うときは、backend を変更するたびに手順2を先にやること(dist が古いまま、または無いままだと失敗する)。

## ブラウザ版アプリの公開手順

アプリは API の URL をビルド時に埋め込むため、API を先に作ります(2回デプロイ)。

```powershell
# 1回目: API などを作る(app/build/web が無ければ Web 配信の中身は空)
npx cdk deploy --profile ehime-navi        # 出力の ApiUrl と WebAppUrl を控える

# アプリをビルド(ApiUrl を埋め込む)
cd ..\app
flutter build web --dart-define=API_BASE_URL=<ApiUrl>
# 地図のキーは build の config.js ではなく、デプロイ時の環境変数 MAPS_API_KEY で渡す(下の「任意の値」)

# 2回目: アプリを S3 / CloudFront に載せる(キャッシュは自動で無効化される)
cd ..\infra
npx cdk deploy --profile ehime-navi
```

以降、アプリだけ更新するときは `flutter build web` → `cdk deploy` だけで済みます。配信する `config.js` は、`build\web` にあるもの(ローカル用のキー入り)を除外し、デプロイ時の `MAPS_API_KEY` から作り直します(`lib/constructs/web.ts`)。そのため開発者のキーが本番に出ることはなく、キーはリポジトリにも置きません。

注意:
- API のブラウザ向け CORS はオリジン `*` で許可しています。認証は `Authorization` ヘッダ(Cookie 不使用)なので、他サイトから勝手にログイン状態を使われることはありません。運営API(`/admin/*`)は `X-Admin-Key` が無いと使えず、そのヘッダは CORS 許可に含めていません。
- ブラウザの保存領域にゲストのトークンを置くため、`WebAppUrl` のドメインが変わると別のゲストとして扱われます(独自ドメインを使う場合は最初から決めておく)。
## 必要な値と渡し方

次の4つは**コードに書かない**。環境変数、または `-c 名前=値` で渡す。両方あれば `-c` が優先。未指定だと synth / deploy は理由を表示して止まる。

| 値 | 環境変数 | `-c` 名 | 用途 |
|---|---|---|---|
| 運営用 APIキー | `ADMIN_API_KEY` | `adminApiKey` | `/admin/*` の `X-Admin-Key`。16文字以上 |
| Gemini APIキー | `GEMINI_API_KEY` | `geminiApiKey` | イベント収集 |
| 運営の通知先メール | `OPERATOR_EMAIL` | `operatorEmail` | 掲載申請の通知先、請求アラートの宛先、収集時の User-Agent の連絡先 |
| SES 送信元メール | `SENDER_EMAIL` | `senderEmail` | 通知メールの From |

任意の値:

| 環境変数 | `-c` 名 | 既定 | 内容 |
|---|---|---|---|
| `GEMINI_MODEL` | `geminiModel` | `gemini-3.5-flash-lite` | 使うモデルID |
| `GOOGLE_GEOCODING_API_KEY` | `googleGeocodingApiKey` | なし | **サーバー用**の Google Geocoding API キー(イベントの場所名から緯度経度を探す)。未指定なら国土地理院の住所検索だけになり、AI収集イベントの多くは地図に出ない。**ブラウザ用の Maps JavaScript API キー(`web/config.js`)とは別のキーにし、API の制限を「Geocoding API」だけにする** |
| `MAPS_API_KEY` | `mapsApiKey` | なし | **ブラウザ用**の Google Maps JavaScript API キー(地図検索の地図表示)。配信する `config.js` に入るため、**ページを開いた人には見える**(Maps JavaScript API の仕組み上、隠せない)。Google Cloud で「ウェブサイトの制限」に `WebAppUrl`、「API の制限」に Maps JavaScript API だけを登録し、1日の上限も設定する。`GOOGLE_GEOCODING_API_KEY` と同じキーは synth で拒否する。未指定なら地図は案内文 |
| `GEOCODE_MAX_PER_RUN` | `geocodeMaxPerRun` | `100` | 1回の実行(収集・承認)で Google に問い合わせる回数の上限(課金の暴走防止) |
| `LISTING_MAX_DAYS` | `listingMaxDays` | `90` | 利用者の掲載の掲載期間(承認日からの日数。1以上)。`api` Lambda の環境変数になる |
| `TABLE_PREFIX` | `tablePrefix` | `ehime-navi-v2-` | DynamoDB テーブル名の接頭辞 |
| `BUDGET_USD` | `budgetUsd` | `10` | 請求アラートの月額上限(USD) |
| `REMOVAL_POLICY` | `removalPolicy` | `retain` | `retain` か `destroy`(下記「削除」参照) |

PowerShell の例(環境変数。コマンド履歴にキーが残りにくいので `-c` よりこちらを勧める):

```powershell
$env:ADMIN_API_KEY   = Read-Host "ADMIN_API_KEY"      # 16文字以上のランダムな文字列
$env:GEMINI_API_KEY  = Read-Host "GEMINI_API_KEY"
$env:OPERATOR_EMAIL  = "operator@example.jp"
$env:SENDER_EMAIL    = "noreply@example.jp"
npx cdk deploy --profile ehime-navi
```

`-c` で渡す場合:

```powershell
npx cdk deploy --profile ehime-navi -c adminApiKey=<値> -c geminiApiKey=<値> -c operatorEmail=<メール> -c senderEmail=<メール>
```

### synth の動作確認だけをする(ダミー値)

AWS 認証情報が無くても `cdk synth` は通る(アカウントは未解決のまま出力される)。ダミー値でよい。

```powershell
$env:ADMIN_API_KEY  = "dummy-admin-key-for-synth-only"
$env:GEMINI_API_KEY = "dummy-gemini-key"
$env:OPERATOR_EMAIL = "operator@example.com"
$env:SENDER_EMAIL   = "noreply@example.com"
npm run synth
```

ダミー値で作った `cdk.out/` をそのままデプロイに使わないこと(`cdk deploy` は毎回 synth し直すが、念のため実値で実行する)。

### 秘密値の扱い(注意)

`ADMIN_API_KEY`・`GEMINI_API_KEY`・`GOOGLE_GEOCODING_API_KEY` は Lambda の環境変数として設定される。そのため CloudFormation テンプレート、Lambda コンソール、`cdk.out/` に平文で入る。`cdk.out/` は git 管理外(`.gitignore`)。AWS アカウントの閲覧権限を持つ人には見える点に留意する。Secrets Manager / SSM に移すには backend 側に取得処理が必要で、今回は backend を変えない前提で環境変数にしている。漏れた場合は値を変えて再デプロイする。

## デプロイ後にやること

1. **SES の送信元メール承認**: デプロイ直後に `SENDER_EMAIL`(運営アドレスが別ならそちらにも)へ AWS から確認メールが届く。メール内のリンクを開いて承認する。**承認するまでメールは送れない**(掲載申請の通知が届かない。申請自体の保存は成功する)。
2. **SES サンドボックス**: 新規アカウントの SES は送信制限(サンドボックス)の可能性が高い。サンドボックス中は**宛先も検証済みである必要がある**。運営アドレスの確認メールも承認する。本番運用で他のアドレスへ送るなら、SES コンソールの「本番アクセスのリクエスト」が必要(審査あり)。
3. **請求アラートの購読確認**: `OPERATOR_EMAIL` に Budgets からの通知が届くか確認する。
4. **Gemini キー**: デプロイ時に渡した値が収集 Lambda に入る。キーを変えるときは環境変数を変えて再デプロイ。
5. **フロントの接続先**: Outputs の `ApiUrl`(`.../prod` まで含む)を渡してビルドする。

   ```powershell
   flutter run --dart-define=API_BASE_URL=<ApiUrl>
   ```
6. **収集元サイトの登録**: 初期状態では収集元は空。運営用 API(`POST /admin/source-sites`、`X-Admin-Key` 付き)で登録する。`permissionType` は必須。許諾の確認は運営作業。

   ```powershell
   Invoke-RestMethod -Method Post -Uri "<ApiUrl>/admin/source-sites" `
     -Headers @{ "X-Admin-Key" = $env:ADMIN_API_KEY } -ContentType "application/json" `
     -Body '{"name":"サイト名","url":"https://...","fetchType":"feed","permissionType":"public"}'
   ```
7. **動作確認**: `POST <ApiUrl>/auth/guest` でゲストトークンが返ること、`GET <ApiUrl>/events`(Bearer 付き)が返ることを確認する。

Outputs: `ApiUrl` / `UserPoolId` / `ClientId` / `AssetBaseUrl` / `AssetBucketName` / `TablePrefix` / `TableNames`。

## コストの注意

- NAT Gateway・VPC を使わない設計。Lambda は VPC の外から DynamoDB・S3・Cognito・SES・外部HTTPへ直接出る。**Lambda に VPC 設定を足すと NAT Gateway が必要になり、月 $40 前後の固定費が出る**(前回の教訓)。
- Bedrock は使わない。AI は AWS 外の Gemini(無料枠)。
- 収集は1日1回、再試行なし。CloudWatch Logs は14日で削除。
- CloudFront は日本を含む PriceClass_200。無料枠超過分は従量課金。
- 請求アラートは通知のみで、課金を止めない。通知が来たら Cost Explorer で原因を確認する。

## 削除 (`cdk destroy`)

```powershell
npx cdk destroy --profile ehime-navi
```

既定の `removalPolicy=retain` では **DynamoDB テーブル・S3 バケット・Cognito ユーザープールは削除されず残る**。実験データ(予約・申請・行動ログ)を誤って失わないための設定で、残したリソースにも課金は続く。

- 再デプロイすると、残っている同名テーブルと衝突して失敗する。手動で削除するか、`-c tablePrefix=...` で名前を変える。
- データごと完全に消したい場合は、**デプロイ時に** `-c removalPolicy=destroy` を付けて反映してから `cdk destroy` する(destroy 時は S3 の中身も自動削除される。取り消せない)。既にデプロイ済みの retain のスタックを destroy に切り替えるには、再デプロイが必要。
- SES のメールアドレスIDと Budgets はスタック削除で消える。

## 構成

```
bin/app.ts                    エントリ。必須値の検証 → スタック生成
lib/config.ts                 値の受け取り(-c / 環境変数)、検証、定数、dist の存在確認
lib/ehime-navi-stack.ts       構成要素の組み立て、Outputs
lib/constructs/data.ts        DynamoDB 12テーブル
lib/constructs/auth.ts        Cognito
lib/constructs/storage.ts     S3 + CloudFront(OAC)
lib/constructs/functions.ts   Lambda 2本、環境変数、IAM
lib/constructs/api.ts         HTTP API、JWT Authorizer、ルート、スロットリング
lib/constructs/schedule.ts    EventBridge Scheduler
lib/constructs/notifications.ts  SES ID、Budgets
```

`lib/constructs/data.ts` の `TABLE_DEFS` は `../backend/src/core/tables.ts` の複製。backend のテーブル定義を変えたら合わせる。

## 未検証 (実デプロイ未実施)

- `cdk deploy` は一度も実行していない。確認したのは `cdk synth` が通り、テンプレートの内容が意図どおりであることまで。
- IAM は最小権限に絞った。実環境で `AccessDenied` が出る可能性がある(特に SES の送信元・宛先 ID の ARN 指定、Cognito の AdminInitiateAuth)。出たら CloudWatch Logs のエラーで該当アクションを確認する。
- HTTP API が最も具体的なルートを優先する仕様に依拠している。`/auth/*` `/admin/*` が認証なしで通り、他が JWT 必須になることは、実環境で未確認。
- JWT Authorizer が弾いたときの 401/403 の本文は API Gateway の形式(`{"message":"Unauthorized"}`)で、`api_contract_v2.md` のエラー形式とは異なる。
- Cognito のユーザープールは Lite プラン。`AdminCreateUser` → `AdminInitiateAuth` が Lite で動くかは実環境で未確認。
