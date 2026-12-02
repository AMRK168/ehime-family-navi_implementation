# 商工会管理システム（Shokokai Admin）

えひめファミリーナビ 商工会職員が日常業務で使用する管理Webアプリケーション。

## 起動方法

```
npm install
npm run dev
```

ブラウザで `http://localhost:5173` を開く。
**ログインは自動です（操作不要）。**

## 技術スタック

- React 18 + TypeScript
- Material UI (MUI)
- Vite
- 認証: AWS Cognito (USER_PASSWORD_AUTH)
- API: AWS API Gateway + Lambda + RDS PostgreSQL

## 主な機能

- KPIダッシュボード（リアルタイム）
- 事業者管理・申請審査
- 投稿モデレーション（AI連携）
- 行政報告用レポート生成
- お知らせ配信・プッシュ通知
- ユーザーサポート（検索・停止）
- イベントソース管理（URL追加・AI判定・テストスクレイプ）

## アカウント情報

詳細は `審査員用アカウント情報.md` を参照。
