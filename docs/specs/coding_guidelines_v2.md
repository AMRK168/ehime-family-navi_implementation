# えひめファミリーナビ v2 — コーディング規約・ファイル分割ルール

> バージョン: 1.0.0
> 作成日: 2026-10-29
> 位置づけ: **実装全体に効く横断ルール**。フロント（`screen_spec_v2.md`）・バック（`backend_spec_v2.md`）・連携（`api_contract_v2.md`）のすべての実装はこの規約に従う。
> 最優先事項: **1画面=1巨大ファイル を禁止し、最初から役割ごとに分割して作る。**

---

## 0. なぜこの規約があるか（現行コードの実測値）

前回完成品 `Completed_0708_ehime` の実測結果:

- lib配下: 164ファイル・総行数 26,474行
- **巨大化した画面ファイル**:
  - `general_group_screen.dart` … **1,834行**（1画面に チャット+投票+メンバー管理+各Widget が全部同居）
  - `search_method_screen.dart` … 1,174行
  - `family_chat_screen.dart` … 1,168行
  - `settings_screen.dart` … 798行
- **完全重複ファイル**:
  - `post_screen_with_rights.dart`（bulletin版 / sns版、各727行）
  - `post_form.dart`（widgets版 / sns版、各562行）

問題: 1ファイルが巨大だと、人もAIも全体を把握できず、1箇所の修正が別の場所を壊す。重複ファイルはどちらが正か分からず、片方だけ直して不整合が起きる。これが前回のバグ多発・修正難航の一因。

→ v2では**最初から分割**する。「肥大化してから分ける」のは大変なので、作る時点で分ける。

---

## 1. ファイル分割の絶対ルール

### ルール1: 1ファイルの行数上限
- **目安 300行、上限 400行**。400行を超えたら必ず分割する。
- 画面（Screen）ファイルは特に肥大化しやすいので、下記ルール2で最初から分ける。

### ルール2: 1画面は役割ごとに最低5種類のファイルに分ける
1つの画面（例: ホーム）は、以下の役割で分割する。**1画面でも自然に5前後のファイルになる。**

| # | 役割 | ファイル名例 | 中身 |
|---|---|---|---|
| 1 | 画面本体 | `home_screen.dart` | 画面の骨格・レイアウト・各部品の配置のみ。ロジックや巨大Widgetは持たない |
| 2 | 子Widget | `widgets/event_card.dart`, `widgets/search_grid.dart` | カード・リスト項目・グリッドなど再利用部品。1部品1ファイル |
| 3 | 状態管理 | `home_providers.dart` | その画面のRiverpod Provider・状態 |
| 4 | ダイアログ/シート | `reservation_sheet.dart`, `code_register_sheet.dart` | ボトムシート・ダイアログ。画面本体に埋め込まない |
| 5 | 画面固有モデル/変換 | `home_view_model.dart` 等 | 画面固有のデータ整形・表示用変換（APIモデルとは別） |

> 「5つに分ける」こと自体が目的ではない。**役割で分けた結果5前後になる**のが正。意味のない機械的分割はしない。

### ルール3: 重複ファイルを作らない
- 同一クラス・同一Widgetを複数ファイルに置かない（現行の post_screen_with_rights / post_form 重複の反省）。
- 共通部品は `presentation/widgets/`（横断）または各機能の `widgets/` に1つだけ置き、importして使い回す。

### ルール4: 1ファイル1責務
- 1ファイルには「1つの画面」または「1つの部品」または「1群のProvider」だけ。
- 無関係なクラスを同居させない。`part of` での巨大分割ではなく、import で疎結合に。

---

## 2. ディレクトリ構成（v2標準）

```
lib/
├── main.dart                     # エントリ・BottomNav・起動フローのみ（肥大化させない）
├── app/
│   ├── router.dart               # 画面遷移の定義
│   ├── theme.dart                # テーマ（みかんオレンジ等）
│   └── bootstrap.dart            # 起動初期化
├── core/
│   ├── api/
│   │   ├── api_client.dart       # Dio単一インスタンス・API_BASE_URL・共通設定
│   │   ├── auth_interceptor.dart # トークン付与・401時refresh（api_contract 1.2準拠）
│   │   └── api_error.dart        # エラーコード→例外マッピング（api_contract 1.8準拠）
│   ├── config/
│   │   └── env.dart              # API_BASE_URL等の環境値（直書き禁止・ここから読む）
│   └── storage/
│       └── secure_storage.dart   # トークン保存（flutter_secure_storage）
├── models/                       # APIレスポンスに1対1対応するデータモデル
│   ├── event.dart
│   ├── reservation.dart
│   ├── event_submission.dart
│   ├── lister_code.dart          # 2026-12-03 廃止（掲載者コードの廃止。business_listing_spec_v2.md 4.7）
│   └── user_attribute.dart
├── repositories/                 # API呼び出しの集約（画面から直接URLを組まない）
│   ├── auth_repository.dart
│   ├── event_repository.dart
│   ├── reservation_repository.dart
│   ├── submission_repository.dart
│   └── attribute_repository.dart
└── features/                     # 画面=機能ごとに分割（ルール2を各featureで適用）
    ├── home/
    │   ├── home_screen.dart
    │   ├── home_providers.dart
    │   └── widgets/ (event_card.dart, search_grid.dart, recommend_carousel.dart ...)
    ├── search/
    │   ├── keyword_search_screen.dart
    │   ├── map_search_screen.dart
    │   ├── date_search_screen.dart
    │   ├── recommend_search_screen.dart
    │   ├── search_providers.dart
    │   └── widgets/
    ├── event_detail/
    │   ├── event_detail_screen.dart
    │   ├── reservation_sheet.dart
    │   └── widgets/
    ├── schedule/
    │   ├── schedule_screen.dart
    │   ├── reservation_list_screen.dart
    │   ├── schedule_providers.dart
    │   └── widgets/
    ├── submission/                 # イベント掲載（index4タブ）
    │   ├── event_submit_screen.dart
    │   ├── code_register_sheet.dart
    │   ├── my_listings_screen.dart
    │   ├── submission_providers.dart
    │   └── widgets/
    ├── locked/                     # 封鎖ページ（Phase1.5）
    │   ├── group_locked_screen.dart    # LINE起動ボタン
    │   └── localens_locked_screen.dart # Instagram起動ボタン
    ├── settings/
    │   ├── settings_screen.dart
    │   ├── user_attribute_screen.dart
    │   ├── settings_providers.dart
    │   └── widgets/
    └── startup/
        └── startup_screen.dart     # ゲスト自動発行
```

> Phase 2 で解放する SNS/チャットは、解放時に `features/group/` `features/localens/` として追加する（Phase 1 では `locked/` のみ）。

---

## 3. 接続の一本化（api_contract と整合）

- **API呼び出しは repositories/ に集約**。画面（features/）からURLを組み立てない。画面は repository のメソッドを呼ぶだけ。
- **Dioは core/api/api_client.dart で単一生成**。認証ヘッダ・エラー処理はインターセプタで共通化。
- **モックを作らない**（接続前提）。接続先は `core/config/env.dart` の `API_BASE_URL` 差し替えのみ。
- この層分けにより、API契約が変わっても repositories/ と models/ だけ直せばよく、全画面を触らずに済む。

---

## 4. 命名規則

| 対象 | 規則 | 例 |
|---|---|---|
| ファイル名 | snake_case | `event_card.dart` |
| クラス名 | PascalCase | `EventCard` |
| 画面クラス | `XxxScreen` | `HomeScreen` |
| 子Widget | `XxxCard` / `XxxTile` / `XxxSheet` | `EventCard`, `ReservationSheet` |
| Provider変数 | `xxxProvider` | `eventsProvider` |
| Repository | `XxxRepository` | `EventRepository` |
| 変数・メソッド | camelCase | `fetchEvents()` |

---

## 5. 状態管理（Riverpod）

- 状態管理は **Riverpod のみ**。go_router等のルーターパッケージは使わない（画面遷移は `Navigator` + `MaterialPageRoute`）。
- **ユーザーIDは単一ソースに統一**（`currentUserIdProvider` 1箇所）。現行の `'current_user'` ハードコードと `'user_001'` 固定の二重化を繰り返さない。
- 画面固有のProviderは各 `features/xxx/xxx_providers.dart` に置く。横断Providerは `core/` に置く。

---

## 6. 禁止事項（前回の失敗の明文化）

| 禁止 | 理由 |
|---|---|
| 1ファイル400行超の画面 | 把握不能・修正時に他を壊す（現行1,834行の反省） |
| 同一クラスの重複ファイル | どちらが正か不明・不整合（現行 post_screen 重複の反省） |
| 画面内に巨大な子Widgetを直書き | 分割ルール違反。widgets/へ切り出す |
| 画面から直接URL/Dioを叩く | 接続が散らばり切替困難（前回の一括切替地獄の反省） |
| Mock層・切替フラグの作成 | 二重実装を生む（接続前提で単一実装） |
| 孤立ファイル（どこからも使われない） | 現行 BusinessDashboardScreen の反省。作らない |

---

## 7. 実装時のチェックリスト

新しい画面/部品を作るとき、以下を満たすこと。

- [ ] 画面本体は400行以内か（超えるなら widgets/ へ分割）
- [ ] 子Widget・シート・Providerを別ファイルに分けたか（ルール2・最低5分割の精神）
- [ ] 同じ部品を重複して作っていないか（既存の widgets/ を再利用したか）
- [ ] API呼び出しを repository 経由にしたか（画面から直接叩いていないか）
- [ ] ユーザーIDを `currentUserIdProvider` から取っているか
- [ ] モデルは `models/` のAPI契約準拠クラスを使っているか
- [ ] 環境値（URL等）を `env.dart` から読んでいるか（直書きしていないか）

---

*本規約は v2 実装の最優先の土台。`screen_spec_v2.md` / `backend_spec_v2.md` / `api_contract_v2.md` のすべての実装はこの規約に従う。*
