# セットアップ・検証・公開の手順

## ローカルで動かす(AWS不要)

必要なもの: Node.js 22 以上、Flutter(3.44 で確認)、Chrome(または Edge)。

### スクリプトで起動する(Windows PowerShell)

リポジトリのルートで実行します。

```powershell
.\start-local.ps1
```

初回は依存関係の取得と、架空のサンプルイベントの投入が走ります。ローカルAPI(`http://localhost:3000`)が別ウィンドウで立ち上がり、元のウィンドウで Chrome にアプリが開きます(終了は `q`)。実行ポリシーで止まる場合は `powershell -ExecutionPolicy Bypass -File .\start-local.ps1`。

### 手動で起動する(ターミナルを2つ使う)

```powershell
# ターミナル1: ローカルAPI(http://localhost:3000)
cd backend
npm install
npm run seed                  # 初回のみ。架空のサンプルイベントを投入
$env:ADMIN_API_KEY = "dev-admin-key"   # ローカル専用の運営用キー
npm run dev                   # 起動したままにする

# ターミナル2: アプリ
cd app
Copy-Item web\config.example.js web\config.js   # 初回のみ(地図のキーを入れる場所。git には載せない)
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000
```

### 外部サービスのキー(任意)

キーが無くても、地図と AI 収集以外は動きます。キーは git に載せないファイルに書きます。

| キー | 置き場所 | 用途 |
|---|---|---|
| Gemini API | `backend/.env` の `GEMINI_API_KEY` | イベント収集(`npm run collect-local`) |
| Google Geocoding API(サーバー用) | `backend/.env` の `GOOGLE_GEOCODING_API_KEY` | 場所名から座標を取得 |
| Google Maps JavaScript API(ブラウザ用) | `app/web/config.js` の `mapsApiKey` | 地図検索の地図表示 |

`backend/.env` の書き方は `backend/.env.example` を参照してください。ブラウザ用の地図キーはページを開いた人に見えるため、Google Cloud でウェブサイトの制限と API の制限(Maps JavaScript API のみ)を掛けます。サーバー用とブラウザ用は別のキーにします。

### うまく動かないとき

| 症状 | 原因と対処 |
|---|---|
| `No supported devices connected` | `-d chrome` を付け忘れている。`flutter devices` に Chrome が出るか確認 |
| 「通信に失敗しました」「オフライン」と出る | ローカルAPIが起動していない。`http://localhost:3000/events` を開いて `401` の JSON が返るか確認 |
| `npm` が見つからない | Node.js をインストールして PowerShell を開き直す |
| 日本語が文字化けする | 初回のみ Google Fonts から日本語フォントを取得するため、インターネット接続が必要 |
| 地図検索で「地図を表示できません」 | `app/web/config.js` が無いか、`mapsApiKey` が空。上の「外部サービスのキー」を参照 |

## 検証コマンド

| 対象 | コマンド | 内容(2026-11 時点の件数) |
|---|---|---|
| backend | `npm run build` | 型検査 |
| backend | `npm run smoke` | ローカルAPIの起動中に全フローを確認(116項目)。サーバーとこのコマンドの両方に `ADMIN_API_KEY` と `GEOCODE_DISABLED=1` を渡す |
| backend | `npm run check-validation` | 収集の検証ロジック・承認時の座標付与(35) |
| backend | `npm run check-schedule` | 収集の優先度・Gemini の上限対応(17) |
| backend | `npm run check-recommend` | おすすめの配点(16) |
| backend | `npm run check-geocode` | 座標の採用基準・場所名の整形・保存期間(24) |
| app | `flutter analyze` / `flutter test` | 静的解析(指摘0) / テスト(85) |
| infra | `npm run synth` | CloudFormation の生成(AWS 接続不要。ダミー値の渡し方は [infra/README.md](../infra/README.md)) |

外部通信をするのは `collect-local`(Gemini・実在サイト)と `backfill-coordinates`(Google)だけです。上の検証コマンドは外部に通信しません。

## AWS へ公開する

手順は [infra/README.md](../infra/README.md) にあります。概要:

1. 値を用意する: 運営用APIキー(16文字以上)、Gemini APIキー、運営の通知先メール、SES の送信元メール、必要なら Google のキー2つ(`GOOGLE_GEOCODING_API_KEY`、`MAPS_API_KEY`)。
2. 先に API だけデプロイして `ApiUrl` を得る → `flutter build web --dart-define=API_BASE_URL=<ApiUrl>` → もう一度デプロイしてアプリを配信する。
3. SES の確認メールを承認する。
4. 収集元サイトを登録する: `cd backend; $env:ADMIN_API_KEY='<運営キー>'; npm run register-sites -- --api <ApiUrl>`(17件。根拠は [source-sites-vetting.md](source-sites-vetting.md))。

配信する `config.js` は、ローカルの `app/web/config.js` ではなく、デプロイ時の環境変数 `MAPS_API_KEY` から infra が作ります。
