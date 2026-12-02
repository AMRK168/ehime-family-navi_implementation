# えひめファミリーナビ（メインアプリ）

子育て世帯に最適な体験がAIで自動的に届くモバイルアプリケーション。

## インストール方法

1. `app-release.apk` をAndroid端末に転送
2. 設定 → セキュリティ → 「提供元不明のアプリ」を有効化
3. APKファイルをタップしてインストール
4. アプリを起動

## ログイン

| メールアドレス | パスワード |
|---|---|
| `reviewer@ehime-navi.dev` | `(公開版では伏せています)` |

## 技術スタック

- Flutter 3.12+ (Dart)
- Riverpod 2.6+ (状態管理)
- Dio (HTTP通信)
- AWS Cognito (認証)
- AWS API Gateway + Lambda + RDS PostgreSQL (バックエンド)
- S3 + CloudFront (メディア配信)

## 主な機能

- AIパーソナライズイベント推薦
- グループ機能（チャット・イベント共有・投票・AI提案）
- LocaLens（チェックイン連動地域SNS）
- 発信権システム（1イベント1権利・7日間有効）
- ポイントシステム（チェックイン報酬・交換）
- チェックイン5層防御

## フォルダ構成

```
app-release.apk          ← インストール用APK
lib/                     ← Flutterソースコード
infrastructure/          ← Lambda + DB マイグレーション
pubspec.yaml             ← Flutter依存関係定義
```

## アカウント情報

詳細は `審査員用アカウント情報.md` を参照。
