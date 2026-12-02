# プラットフォーム管理システム（Platform Admin）

えひめファミリーナビ プラットフォーム全体を管理するSuper Admin向けWebアプリケーション。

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

- システム監視・KPIダッシュボード
- フィーチャーフラグ管理（20個のON/OFF切替）
- 事業者ティア管理
- AIモデレーション設定
- テナント（エリア）管理
- デジタル商品券マスタ管理
- イベントソース管理（テナント横断・AI判定オーバーライド・一括操作）
- 仕様変更承認ワークフロー

## アカウント情報

詳細は `審査員用アカウント情報.md` を参照。
