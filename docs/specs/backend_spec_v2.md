# えひめファミリーナビ v2 — バックエンド設計書（実証実験 / 県支給AWSアカウント）

> バージョン: 1.0.0
> 作成日: 2026-10-29
> 対象: フロント仕様 `screen_spec_v2.md` を動かすためのサーバー側設計
> 前提: 県支給AWSアカウント・リージョン東京（`ap-northeast-1`）・**コスト最優先（無料枠にできるだけ収める）**
> 読者想定: 初学者でも判断・理解できるよう、専門用語には「何者か／このアプリで何に使うか」を添える。

---

## 0. この設計書の目的と読み方

フロント（アプリ画面）は、データの取得・保存をすべて「サーバー（バックエンド）」に頼る。本書はそのサーバー側を定義する。

- **何を作るか**: アプリからの要求（イベント一覧がほしい、予約したい、掲載申請したい等）に応える仕組み。
- **どう作るか**: AWSの「使った分だけ課金される安いサービス」を組み合わせる。小規模な実証実験なら、ほぼ無料枠で収まる見込み。
- **誰が構築するか**: コードとAWS自動構築スクリプト(CDK)はこちらで用意。あなたは手順通りコマンドを打つだけ（認証情報は渡さない。あなたのPC内に留める）。

---

## 0.5 接続方針（モックを作らない・フロントと共通）

前回開発の「Mock実装とAWS実装の二重化 → 一括切替で大量の手戻り」を根絶するため、v2は**最初から接続前提の単一実装**とする。

- サーバーは実APIの1系統のみ。フロントにMock層・切替フラグ（`enableAws*`）は作らせない。
- フロントの開発中は、本契約（`api_contract_v2.md`）に準拠した**ローカルAPIサーバー**を立てて繋ぐ。本番切替は `API_BASE_URL` 差し替えの1箇所のみ。
- API連携の詳細（リクエスト/レスポンス/エラーの形）は `api_contract_v2.md` を正とする。

---

## 1. 使うAWSサービス（用語解説つき）

| サービス | 何者か（ざっくり） | このアプリでの用途 | コスト感 |
|---|---|---|---|
| **API Gateway** | アプリとサーバーの「受付窓口」。アプリからのHTTP要求を受け取る入口 | アプリの全API要求の入口 | 無料枠: 月100万リクエストまで無料（実験規模なら十分） |
| **Lambda** | サーバーを常時起動せず、要求が来たときだけ動く「処理の実行役」。使わない間は課金されない | 各API要求の中身の処理（イベント取得・予約・掲載申請など） | 無料枠: 月100万回・40万GB秒まで無料 |
| **DynamoDB** | 使った分だけ課金される「データ保管庫」(NoSQLデータベース)。項目をキーで高速に出し入れできる | イベント・予約・掲載申請・掲載者コード（2026-12-03 廃止。事業者・引き継ぎコード・運営への連絡に置き換え）・ゲスト・行動ログの保存 | 無料枠: 25GB保存＋一定の読み書きまで無料。オンデマンド課金で小規模なら実質無料 |
| **Cognito** | ユーザーの「本人確認」基盤 | ゲストアカウントの自動発行とトークン発行 | 無料枠: 月5万MAUまで無料 |
| **S3** | ファイルの「保管庫」。画像など大きなファイル向け | イベント画像・掲載申請の添付画像の保存 | 無料枠: 5GB・一定転送まで無料 |
| **SES** | サーバーから「メールを送る」サービス | 掲載申請が来たときの運営への通知メール | 1000通あたり数円程度。実験規模なら極小 |
| **CloudWatch** | AWSの「ログ・監視」。何が起きたか記録される | エラーログ・動作ログの確認・請求アラート | 無料枠内で収まる見込み（ログは最小限に） |
| **EventBridge Scheduler** | 「毎日この時刻に実行」のタイマー | イベント収集Lambdaを1日1回起動 | 無料枠内の見込み |
| ~~Bedrock~~（使わない） | AWS上のAI。トークン課金 | **使用しない**。AIはAWS外のGeminiを使う | 前回これで$200/月を消費。v2では不採用 |

> **コスト方針の最重要点**: 前回 AWS Bedrock で無料クレジット$200を約1ヶ月で使い切った教訓から、**AIはAWSの外（Gemini無料枠）に置き**、収集Lambdaは**VPCに入れない（NAT Gateway不要）**。詳細は 8.5.6。

> **コスト方針の要点**: サーバーを常時立てる方式（EC2など）は使わない。「要求が来たときだけ動く」Lambda + DynamoDB の**サーバーレス構成**にすることで、使わない時間は課金ゼロ。実証実験の小規模トラフィックなら、多くが無料枠に収まる見込み。

---

## 2. 全体構成図（データの流れ）

```
[Flutterアプリ]
     │  HTTPリクエスト（HTTPS）
     ▼
[API Gateway]  ← 受付窓口。認証トークンをここで検証
     │
     ▼
[Lambda]  ← 要求ごとの処理役（複数の関数に分割）
     │
     ├─▶ [DynamoDB]  ← イベント/予約/掲載申請/コード/ゲスト/ログ を保存
     ├─▶ [S3]        ← 画像ファイルを保存
     ├─▶ [Cognito]   ← ゲスト発行・トークン検証
     └─▶ [SES]       ← 掲載申請を運営へメール通知
            │
            ▼
      [運営(あなた)のメール]
```

> ゲスト認証: アプリ起動時にCognitoがゲスト用トークンを発行。以降アプリは毎回そのトークンを添えて要求し、API Gatewayが正当性を検証する。これにより「個人情報を取らずに、同じ端末を同じ利用者として扱う」ことを実現する。

---

## 3. データ設計（DynamoDBテーブル）

DynamoDB は「テーブル」にデータを貯める。各テーブルの主キー（データを一意に特定する鍵）と主な項目を定義する。

### 3.1 Events（イベント）
| 項目 | 内容 |
|---|---|
| eventId（主キー） | イベント一意ID |
| title / description / locationName | タイトル・説明・場所名 |
| latitude / longitude | 緯度経度（地図検索用） |
| startDate / endDate | 開催日時 |
| category | カテゴリ（検索フィルタ用） |
| imageUrl | S3の画像URL |
| source | 出所（`ai_collected`=AI収集 / `user_submitted`=ユーザー掲載） |
| sourceSiteId | 収集元サイトID（ai_collected の場合。SourceSitesを参照） |
| source_url | 出典URL（ai_collected の場合・信憑性/説明責任のため必須） |
| completeness | 情報完全度: `full`（必須項目が揃う）/ `partial`（名前のみ等・詳細不足）。※アプリ側は「欠けた項目を無理に埋めず正直に表示する」ためだけに使う。出典リンク・AI注釈の出し分けには使わない（それらはAI収集イベント全件に常時表示） |
| missingFields | 欠けている項目名の配列（partialの場合。例 `["startDate","description"]`）。欠けた項目を「—」表示にするために使う |
| submissionStatus | `pending`/`approved`/`published`（掲載申請由来の場合。実装は `published` / `withdrawn`） |
| listerCode | 掲載者コード（ユーザー掲載の場合、どの掲載者のものか）。**2026-12-03 廃止**（`ownerBusinessId` に置き換え） |
| displayDeadline | 掲載期限 |
| createdAt | 作成日時 |
| priceBand | 料金帯 `free`/`upTo1000`/`upTo3000`/`over3000`/`unknown`（2026-12-03 追加。AI収集は `unknown`） |
| hours | 開催時間 `{mode:'unknown'}` / `{mode:'daily', slots}` / `{mode:'weekly', days:{sun..sat}}`（1日2つまで。2026-12-03 追加） |
| closedDates / hoursNote | 期間内のお休みの日（`YYYY-MM-DD[]`）/ 時間の補足（60字以内）（2026-12-03 追加） |
| ownerBusinessId | 掲載した事業者（ユーザー掲載のみ。API では出さない。2026-12-03 追加） |
| approvedAt / expiresAt | 承認日時 / 掲載期間の最終日（承認日 + `LISTING_MAX_DAYS`。2026-12-03 追加） |
| withdrawnAt | 掲載者が取り下げた日時（2026-12-03 追加） |

> 2026-12-03 以降、ユーザー掲載の `startDate` / `endDate` は日付だけ（`YYYY-MM-DD`）。時刻は `hours` で持つ。詳細は `business_listing_spec_v2.md` 2・3章。

> 検索（キーワード/地図/日付/カテゴリ）は、小規模なら Lambda がEventsを読み込んで絞り込む方式で足りる。将来データが増えたら OpenSearch 等を検討（Phase 2以降・今は不要）。

### 3.2 Reservations（予約）
| 項目 | 内容 |
|---|---|
| userId（主キー・パーティション） | ゲストのユーザーID |
| reservationId（ソートキー） | 予約一意ID |
| eventId | 予約したイベント |
| reservedDate | 予約日（YYYY-MM-DD） |
| status | `active`/`cancelled` |
| createdAt | 作成日時 |

> 同一ユーザー×同一イベント×同一日の重複予約はサーバー側で弾く。

### 3.3 EventSubmissions（掲載申請）
| 項目 | 内容 |
|---|---|
| submissionId（主キー） | 申請一意ID |
| eventDraft | 申請されたイベント内容（title/日時/場所/説明/画像） |
| applicantContact | 申請者の連絡先電話番号（**必須**・運営確認用） |
| phonePublishAllowed | 電話番号の掲載可否（true/false。ラジオボタンの結果） |
| status | `received`/`approved`/`rejected`/`published` |
| submittedByUserId | 申請したゲストのユーザーID |
| createdAt | 申請日時 |

> **重要（個人情報分離）**: `applicantContact`（連絡先）は運営確認用。公開掲載（Eventsへの反映）時は、`phonePublishAllowed=false` なら電話番号を除外する。また、本テーブルは **UserAttributes（匿名属性）と結合しない**。

### 3.4 ListerCodes（掲載者コード）（2026-12-03 廃止）

> **廃止**: 掲載者コードは事業者アカウント方式に置き換えた（`business_listing_spec_v2.md` 4章）。CDK はこのテーブルを定義しない。以下は作成時点の記録。

| 項目 | 内容 |
|---|---|
| code（主キー） | 掲載者承認コード（運営が承認時に発行） |
| ownerEventIds | このコードが管理できるイベントID群 |
| issuedAt / revoked | 発行日時・無効化フラグ |

> 承認時に運営がコードを発行→申請者に通知→アプリでコード登録すると掲載管理タブが解放される（フロント S-10/S-11）。

### 3.4b Businesses（事業者）（2026-12-03 追加）
| 項目 | 内容 |
|---|---|
| businessId（主キー） | `biz_` + ランダム |
| name | 事業者名（運営の管理用。公開しない） |
| contactPhone | 運営からの連絡先（申請の連絡先を引き継ぐ。公開しない。権限の失効で消す） |
| memberUserIds | 権限を持つゲストIDの一覧 |
| status | `active` / `revoked` |
| createdAt / lastActiveAt / revokedAt | 作成日時 / メンバーの最後の利用日時 / 停止日時 |

### 3.4c BusinessLinks（引き継ぎコード）（2026-12-03 追加）
| 項目 | 内容 |
|---|---|
| code（主キー） | `LINK-XXXX-XXXX`（0/O/1/I を除く） |
| businessId | 加わる事業者 |
| createdAt / expiresAt | 発行日時 / 期限（発行から72時間） |
| usedAt / usedByUserId | 使った日時・ゲスト（1回限り） |

### 3.4d ListingRequests（運営への連絡）（2026-12-03 追加）
| 項目 | 内容 |
|---|---|
| requestId（主キー） | 連絡一意ID |
| businessId / eventId | 送った事業者 / 対象のイベント |
| type | `change`（変更の申請）/ `consult`（相談） |
| changes / message | 変更の内容（`change` のみ）/ 本文（1000字以内） |
| status | `open` / `applied` / `rejected` / `answered` |
| createdByUserId / createdAt | 送ったゲスト / 送信日時 |
| resolvedAt / operatorNote | 処理日時 / 運営のひとこと |

> Guests には、引き継ぎコードの入力の失敗回数（`linkFailures`）も持つ（60分に5回で429）。

### 3.5 Guests（ゲスト）
| 項目 | 内容 |
|---|---|
| userId（主キー） | ゲスト一意ID（Cognitoのsub） |
| createdAt / lastSeenAt | 作成・最終アクセス |

> 個人情報（氏名・メール・電話）は持たない。

### 3.6 UserAttributes（匿名属性・任意）
| 項目 | 内容 |
|---|---|
| userId（主キー） | ゲストユーザーID |
| familyComposition | 家族構成（大人/子ども人数・子の年齢帯） |
| ageBand | 年代 |
| municipality | 愛媛県の市町村（**番地なし**） |
| interestCategories | 興味カテゴリ |

> すべて任意。選択式のみ。**EventSubmissionsの連絡先とは結合しない**（個人特定を防ぐ）。端末にも保持し、サーバーには匿名属性として集計用に送る（送信自体も任意にできる）。

### 3.6b Visits（来訪記録・本人のみ非公開）
| 項目 | 内容 |
|---|---|
| userId（主キー・パーティション） | ゲストのユーザーID |
| visitId（ソートキー） | 来訪記録一意ID |
| eventId | 対象イベント |
| via | 到達経路（recommend/keyword等。計測用） |
| visitedAt | 記録日時 |

> 「行ってきた」の本人記録。**他ユーザーには一切公開しない**（SNS/口コミ化を避け、電気通信事業法リスクを回避）。コメント欄は持たない。ユーザー指標と来訪の確実性の計測に使う。

### 3.7 SourceSites（イベント収集元サイト）
| 項目 | 内容 |
|---|---|
| siteId（主キー） | 収集元サイト一意ID |
| name | サイト名（運営が識別するための名前） |
| url | 収集対象のURL（ページ or フィード） |
| fetchType | 取得方法: `feed`（RSS/iCal等の公式配信）/ `html`（ページHTML取得+AI抽出） |
| **permissionType** | **許諾区分（必須）**: `public`（公的機関）/ `permitted`（許諾取得済み）/ `feed`（公式配信） |
| permissionNote | 許諾の証跡（許可を取った日・担当者・連絡方法など。運営が手入力） |
| enabled | 収集ON/OFF |
| lastCollectedAt | 最終収集日時 |
| lastResult | 最終収集結果（成功件数・失敗理由） |
| createdAt | 登録日時 |

> **運営が後から追加/削除できる**（運用要件）。`permissionType` は必須で、**無許諾の第三者サイト（層3）は登録できない運用**とする。許可取り交渉は運営が手動で行い、その証跡を `permissionNote` に残す。

### 3.8 ActivityLogs（行動ログ・計測用）
| 項目 | 内容 |
|---|---|
| logId（主キー） | ログ一意ID |
| userId | ゲストユーザーID（匿名） |
| eventType | `event_view`/`event_tap`/`search`/`reserve`/`submit`/`attribute_set` 等 |
| payload | 付随情報（対象eventId・検索条件・推薦経由か等） |
| createdAt | 発生日時 |
| isBusiness | 送ったゲストが事業者のメンバーなら `true`（2026-12-03 追加。実証実験の集計から外す） |

> 実証実験の「検証」を成立させる最重要データ。詳細な計測仕様は別書 `measurement_spec_v2.md`（後日作成）で定義。

---

## 4. API一覧（アプリ↔サーバーの窓口）

すべて API Gateway 経由。認証が必要なものはゲストトークンを添える。

### 4.1 認証・ゲスト
| メソッド | パス | 役割 | 対応フロント |
|---|---|---|---|
| POST | `/auth/guest` | ゲストアカウント発行（初回）。トークンを返す | S-00 |
| POST | `/auth/refresh` | トークン再発行（期限切れ時のサイレント再認証） | S-00 |

### 4.2 イベント
| メソッド | パス | 役割 | 対応フロント |
|---|---|---|---|
| GET | `/events` | イベント一覧取得（クエリでキーワード/カテゴリ/日付範囲フィルタ） | S-01〜S-05 |
| GET | `/events/{eventId}` | イベント詳細取得 | S-06 |
| GET | `/events/recommend` | AI推薦イベント取得 | S-01, S-04 |

### 4.3 予約
| メソッド | パス | 役割 | 対応フロント |
|---|---|---|---|
| GET | `/reservations` | 自分の予約一覧取得 | S-07, S-08 |
| POST | `/reservations` | 予約作成（eventId + reservedDate）。重複はエラー | S-06 |
| DELETE | `/reservations/{reservationId}` | 予約キャンセル | S-08 |

### 4.4 掲載申請・承認
| メソッド | パス | 役割 | 対応フロント |
|---|---|---|---|
| POST | `/submissions` | 掲載申請を保存し、運営へメール通知（SES） | S-09 |
| POST | `/lister-codes/verify` | 掲載者コードの検証（登録時）。**2026-12-03 廃止** | （S-10 廃止） |
| GET | `/my-listings` | 自分の事業者の掲載イベント一覧（ゲストIDで判定。2026-12-03 変更） | S-11 |
| PUT | `/my-listings/{eventId}` | 掲載イベントの編集。**2026-12-03 廃止** | — |
| GET | `/me/business` | この端末が事業者のメンバーか（2026-12-03 追加） | 掲載管理タブ |
| POST | `/business-links/redeem` | 引き継ぎコードの入力（2026-12-03 追加） | S-14 |
| PUT | `/my-listings/{eventId}/schedule` | 日程・お休みの変更（すぐ反映。2026-12-03 追加） | S-11 |
| POST | `/my-listings/{eventId}/withdraw` | 掲載の取り下げ（2026-12-03 追加） | S-11 |
| POST | `/my-listings/{eventId}/requests` | 運営への連絡（変更の申請 / 相談。2026-12-03 追加） | S-11 |
| GET | `/my-listings/requests` | 送った連絡の一覧（2026-12-03 追加） | S-11 |

### 4.5 属性・ログ
| メソッド | パス | 役割 | 対応フロント |
|---|---|---|---|
| PUT | `/attributes` | 匿名属性の保存（任意） | S-15 |
| POST | `/logs` | 行動ログの記録（計測） | 全画面 |

### 4.6 運営用（S-09b・後日/最小構成）
| メソッド | パス | 役割 |
|---|---|---|
| GET | `/admin/submissions` | 申請一覧の閲覧（運営のみ） |
| POST | `/admin/submissions/{id}/approve` | 承認＋公開（電話掲載可否を反映）＋申請したゲストに事業者の権限（2026-12-03 にコード発行から変更） |
| GET | `/admin/businesses` | 事業者一覧（2026-12-03 追加） |
| POST | `/admin/businesses/{id}/link-codes` | 引き継ぎコードの発行（2026-12-03 追加） |
| DELETE | `/admin/businesses/{id}/members/{userId}` | メンバーを外す（2026-12-03 追加） |
| POST | `/admin/businesses/{id}/revoke` | 事業者の停止（2026-12-03 追加） |
| GET | `/admin/requests` | 掲載者からの連絡の一覧（2026-12-03 追加） |
| POST | `/admin/requests/{id}/approve` / `reject` | 連絡の承認（変更の反映）/ 見送り（2026-12-03 追加） |
| GET | `/admin/source-sites` | 収集元サイト一覧の閲覧（運営のみ） |
| POST | `/admin/source-sites` | 収集元サイトの追加（permissionType必須） |
| PUT | `/admin/source-sites/{siteId}` | 収集元サイトの編集/有効無効切替 |
| DELETE | `/admin/source-sites/{siteId}` | 収集元サイトの削除 |

> 運営用APIは認証を一般ゲストと分ける（運営専用キー等）。最小構成では「申請はメールで届く→運営が確認→承認APIを叩く（簡易ツール or 手動）」で回す。専用管理画面は必須ではない。

---

## 5. 主要フローの処理手順

### 5.1 ゲスト発行（起動時）
1. アプリ初回起動 → `POST /auth/guest`
2. Lambda が Cognito でゲストを作成、`userId`(sub) と トークンを取得
3. Guests テーブルに記録 → トークンをアプリへ返す
4. アプリは `flutter_secure_storage` にトークン保存、以降の要求に添える

### 5.2 掲載申請（S-09）
1. アプリで申請フォーム入力 → `POST /submissions`
2. Lambda が EventSubmissions に保存（`status=received`、連絡先・掲載可否も保存）
3. Lambda が SES で運営のメールへ通知（申請内容の要約。※連絡先も含む=運営確認用）
4. アプリに「申請受付」完了を返す
5. （後日/運営）運営が電話/現地確認 → `POST /admin/submissions/{id}/approve`（任意で `businessId` / `businessName`）
6. Lambda が事業者を決める（指定の事業者 → 申請者がすでにメンバーの事業者 → 新しい事業者の順）。申請したゲストがまだメンバーでなければ Businesses に加える
7. Lambda が Events に公開データを作成（`phonePublishAllowed=false` なら電話番号を除外。`ownerBusinessId`・`approvedAt`・`expiresAt` = 承認日 + `LISTING_MAX_DAYS`（既定90）。終了日が上限を超えれば縮める）、`status=published`

> 2026-12-03 変更: 旧 6.「ListerCodes にコード発行」と 7.「運営が申請者へコードを通知」は廃止した（`business_listing_spec_v2.md` 4.2）。

### 5.3 掲載管理の解放（S-11）
1. 申請者がアプリを開く → `GET /me/business` が `isBusiness: true` → 掲載管理タブ出現（コードの登録は不要）
2. `GET /my-listings` で自分の事業者のイベント取得。日程・お休みは `PUT /my-listings/{eventId}/schedule` ですぐ反映、それ以外は `POST /my-listings/{eventId}/requests` で運営に申請
3. 権限はログイン情報のゲストIDだけで判定する。他の事業者のイベントは、存在しない場合と同じ `404`
4. 別の端末で使うときは、運営が `POST /admin/businesses/{id}/link-codes` で引き継ぎコードを発行し、その端末で `POST /business-links/redeem`

> 2026-12-03 変更: 旧手順（`POST /lister-codes/verify` → 端末にコード保存 → `PUT /my-listings/{eventId}` で編集）は廃止した。

### 5.3b 権限の失効（毎日・2026-12-03 追加）
- 毎日の収集の後に `businessSweep` が動く。メンバーのゲストの `lastSeenAt` の最新から365日を過ぎた事業者は、メンバーを空にして `status=revoked` にし、`contactPhone` を消す。掲載イベントのデータは残す。
- そのため収集の Lambda は Businesses と Guests も読み書きする。

### 5.4 予約（S-06→S-07）
1. イベント詳細で予約 → `POST /reservations`
2. 重複チェック（同一ユーザー×イベント×日）通過 → Reservations に保存
3. アプリのスケジュールカレンダーに自動反映（`GET /reservations`）

---

## 6. セキュリティ・個人情報の扱い

| 項目 | 方針 |
|---|---|
| 個人情報 | 氏名・メール・住所（番地）は取得しない。ゲスト前提 |
| 連絡先電話番号 | 掲載申請時のみ必須取得。運営確認用。掲載可否ラジオに従い公開可否を制御 |
| 匿名属性 | 選択式・任意・市町村まで。連絡先と結合しない |
| 通信 | 全てHTTPS |
| 認証 | API Gateway でトークン検証。未認証要求は拒否 |
| 運営API | 一般ゲストと認証分離（運営専用の資格情報） |
| ログ | 個人を特定できる値を payload に入れない（userIdは匿名ゲストID） |

---

## 7. インフラ構築方法（IaC・初学者向け手順の方針）

- **AWS CDK**（TypeScript）で全リソースをコード定義する。CDKは「作りたいAWS構成をコードで書くと、1コマンドで自動構築してくれる」ツール。手作業のコンソール設定が不要になり、再現性が高い。
- 構築時の流れ（詳細手順は構築時に別途提供）:
  1. 県アカンウトのキーを**別名プロファイル**（例 `ehime-ken`）として登録（あなたのPC内のみ。私には渡らない）
  2. `npm install -g aws-cdk` でCDK導入
  3. `cdk bootstrap --profile ehime-ken`（初回のみ・構築準備）
  4. `cdk deploy --profile ehime-ken`（これでAWSに全リソースが自動構築される）
- **誤課金防止**: コマンドは必ず `--profile ehime-ken` を付け、個人アカウント（`default`）に作らないようにする。構築前に無効な個人キーは削除してもよい。
- **コスト監視**: 構築と同時に請求アラート（CloudWatch Budgets、例: 月500円超で通知）も設定する。

---

## 8. コスト見積り（実証実験・小規模の目安）

| サービス | 想定使用量 | 月額目安 |
|---|---|---|
| Lambda | 数万〜十数万リクエスト | 無料枠内（¥0想定） |
| API Gateway | 同上 | 無料枠内（¥0想定） |
| DynamoDB | オンデマンド・小容量 | ほぼ無料〜数十円 |
| Cognito | 数百〜数千MAU | 無料枠内（¥0想定） |
| S3 | 画像数百MB | ほぼ無料〜数十円 |
| SES | 申請通知 月数十通 | 数円 |
| **合計** | | **概ね無料枠内〜月数百円** |

> 上記は小規模実験の目安。参加者数・画像量が想定を超えると増える。請求アラートで監視するので、急増しても早期に気づける。

---

## 8.5 イベント収集（毎日・指定サイトから確実に収集）

実証実験の核心。前回の失敗（AIにサイト探索まで任せて精度が低下）を踏まえ、**「新サイトの自動発見はしない。運営が指定した信頼できるサイトから、毎日確実に情報を抽出する」**方針とする。

### 8.5.1 構成

```
[EventBridge Scheduler]  毎日 決まった時刻に起動（cron式）
        ▼
[Lambda 収集関数]
  1. SourceSites から enabled=true のサイト一覧を取得
  2. 各サイトを処理:
       - fetchType=feed → RSS/iCal等の公式配信を解析（優先・最も安全）
       - fetchType=html → ページHTMLを取得 → Gemini(構造化出力)でイベント抽出
  3. 抽出結果を検証（必須項目の有無・日付の妥当性・重複判定）
       - 必須項目（日時・場所・説明）が揃う → completeness=full
       - 名前のみ等で項目が欠ける／元サイトが2段階遷移で詳細を取れない → completeness=partial
         （欠けた項目を missingFields に記録。アプリ側はこれを「—」で正直に表示する）
       - source_url は full/partial を問わず**必ず保持**（アプリはAI収集イベント全件で出典リンクとAI注釈を常時表示する）
  4. Events へ保存/更新（source=ai_collected、source_url・completeness・missingFields と収集日時を付与）
  5. 収集結果を SourceSites.lastResult とログに記録
        ▼
  一部サイトが失敗しても他サイトの処理は継続（失敗はログで運営に可視化）
```

### 8.5.2 使用技術（2026年時点の確認結果）

| 要素 | 技術 | 根拠・備考 |
|---|---|---|
| 定期起動 | **AWS EventBridge Scheduler** | cron式で「毎日この時刻」に Lambda を起動。1日1回程度なら無料枠内の見込み。[AWS公式](https://docs.aws.amazon.com/eventbridge/latest/userguide/using-eventbridge-scheduler.html) |
| 情報抽出AI | **Gemini Flash系（構造化出力）** | ページから「イベント情報」をJSONスキーマで抽出。[Google公式: Structured output](https://ai.google.dev/gemini-api/docs/structured-output)。出力をスキーマに従わせられるため抽出の確実性が高い |
| 無料枠 | Gemini無料枠 1日 約250件（Flash）〜約1,000件（Flash-Lite） | 用途は「1日 × 指定サイト数」程度（例: 10サイトで1日10回）。無料枠に十分収まる。ただし無料枠の数値は変動しうる（[Google公式は上限をAI Studioで確認するよう案内](https://ai.google.dev/gemini-api/docs/pricing)）ため、上限に依存しすぎない設計とする |
| 検索(新サイト発見) | **使わない** | Brave Search等によるサイト自動発見は信憑性リスクのため不採用。収集源は運営指定のみ |

> ※ 無料枠・レート上限はGoogle側の方針で変動しうるため、収集は低頻度（1日1回・サイト単位）に抑え、429（レート超過）時はリトライ/翌日回しで吸収する設計にする。Content was rephrased for compliance with licensing restrictions.

### 8.5.3 収集源の許諾3層（信憑性・法令遵守）

収集源を許諾レベルで分類し、**層3は採用しない**。

| 層 | 区分(permissionType) | 内容 | 採否 |
|---|---|---|---|
| 層1 | `public` | 県・市町村・観光協会等の公的機関ページ、**ユーザー掲載イベント（承認済み）** | 採用（無条件で安全） |
| 層2 | `permitted` | 民間サイト等で、運営が掲載許可を取得したもの | 採用（量を補う主戦場。許可取りは運営が手動） |
| 層2 | `feed` | RSS/iCal/公式API等、サイト側が配信を意図しているもの | 採用（最も堂々と使える。取得はこれを優先） |
| 層3 | （該当なし） | 無許諾の第三者サイト | **不採用**（咎められていない前例があっても、公的実証実験では信用リスクが労力に見合わない） |

### 8.5.4 量が足りない問題への補強策

県指定の公的ページだけではイベント掲載が少ないため、以下で量を補う。

1. **ユーザー掲載を主役に**: アプリの強み「手軽な掲載」を供給源の中心に据える。AI収集は初期の呼び水。掲載が増えれば収集が細くても実験は成立する。
2. **RSS/公式配信を優先**: 指定サイト登録時、RSS等があれば `fetchType=feed` を優先。取得が正当化しやすく安定する。
3. **層2の許可取得**: 情報が豊富な民間サイトは、運営が手動で掲載許可を取り `permitted` として登録。「県の実証実験」の看板は許可取得に有利（掲載側にも集客メリット）。

### 8.5.5 著作権・出典の扱い

- 抽出するのは**事実情報中心**（イベント名・日時・場所・主催）。これらは著作物性が低く転載問題になりにくい。
- 紹介文は**丸ごとコピーせず要約**し、**出典リンク（source_url）を必ず付与**する。
- 各イベントに `source_url` と収集日時を保持し、「なぜ掲載しているか」を常に説明できる状態にする（信憑性・説明責任）。
- サーバー負荷に配慮し、収集は1日1回・低頻度に限定する。

### 8.5.6 コスト設計（前回$200/月を溶かした教訓の反映）

> **前回の実績（失敗）**: 前回は AIに **AWS Bedrock** を使用し、「AWSで済む部分は徹底的にAWSを利用」する構成だった。スクレイピングでページHTML全文をBedrockに渡す処理を1日2回繰り返した結果、**開発から約1ヶ月で半年分の無料クレジット$200 USDを消費**した。Lambdaも複雑で、VPC+NAT Gateway（月$40前後の固定費）が混入していた疑いもある。

v2は思想を逆転し、**「AIはAWS外の無料枠・AWSは必要最小限・Lambdaは単純」**とする。

| 項目 | 前回（高額） | v2（低コスト） | 効果 |
|---|---|---|---|
| AI | **AWS Bedrock**（トークン課金・AWS内） | **Gemini（AWS外・無料枠）** | 最大の課金源を断つ。AWS課金に乗らない |
| 収集頻度 | 1日2回 | **1日1回** | 呼び出し半減 |
| AIに渡す量 | **ページHTML全文**（重い） | **本文のイベント該当部分だけに絞る**（ナビ/フッター/広告を除去してから渡す） | トークン削減＋誤抽出も減る（一石二鳥） |
| Lambda | 複雑 | **単純・単一責務**（取得→本文抽出→AI抽出→検証→保存のみ） | 実行時間・メモリ削減 |
| ネットワーク | VPC+NAT の疑い | **Lambdaを VPC に入れない（NAT Gateway を使わない）** | 月$40前後の固定費を排除。※これは最重要。DynamoDB/S3/外部HTTPはVPC無しで到達可能 |
| 請求監視 | 気づくのが遅れた | **請求アラートを低閾値（例: 月$10超で通知）で最初から設定** | $200を溶かす前に気づける |
| ログ | （過多の疑い） | CloudWatch Logs は最小限。保持期間も短く設定 | 取り込み・保存課金を抑制 |

**設計上の必須事項（再構築時に厳守）**:
1. **AIは AWS Bedrock を使わない。AWS外の Gemini（無料枠）を使う。**
2. **収集 Lambda を VPC に入れない（NAT Gateway を作らない）。**
3. **AIに渡すテキストは本文抽出後に絞る（HTML全文を渡さない）。**
4. **請求アラートを低閾値で必須設定。**
5. 収集は1日1回。前回と内容が変わっていないページはスキップ（再抽出しない）。

### 8.5.7 Gemini 抽出スキーマと誤抽出対策（前回の誤抽出を防ぐ）

> **前回の実績（失敗）**: 「このページからイベントを抜き出して」と曖昧に指示したため、**イベントではない定例・案内情報**（例: 「県庁が空いている時間 月火水木金 〜〜」）がイベントとして多数誤登録された。特にサイト更新が無い期間に、AIが無理に何かを抽出して誤登録が増えた。

対策は **4段構え**: ①厳格なJSONスキーマ ②除外基準の明示 ③「0件でよい」の許可 ④サーバー側の二重検証。

#### ① JSONスキーマ（Geminiの構造化出力で強制する形）

Geminiに「以下のスキーマに従ったJSONだけを返す」よう構成する（`responseSchema`）。

```jsonc
{
  "type": "object",
  "properties": {
    "events": {
      "type": "array",
      "description": "ページから抽出した、開催日が定まった催し物のみ。該当が無ければ空配列。",
      "items": {
        "type": "object",
        "properties": {
          "isEvent":    { "type": "boolean", "description": "開催日が定まった催し物ならtrue。営業時間/施設案内/常設/定例窓口はfalse" },
          "eventType":  { "type": "string", "enum": ["festival","exhibition","experience","market","performance","workshop","other","not_an_event"] },
          "title":      { "type": "string" },
          "startDate":  { "type": "string", "description": "具体的な開催日。YYYY-MM-DD形式のみ。曜日・『随時』・『平日』・『毎週』等は入れない（その場合は空文字）" },
          "endDate":    { "type": "string", "description": "終了日。単日ならstartDateと同じ。YYYY-MM-DD形式のみ" },
          "locationName": { "type": "string" },
          "description":  { "type": "string", "description": "事実情報の要約。元サイトの文章を丸写ししない。120字以内" },
          "confidence": { "type": "number", "description": "抽出の確信度 0.0〜1.0" },
          "sourceDetailUrl": { "type": "string", "description": "詳細が別ページにある場合その2段階目URL。無ければ空文字" }
        },
        "required": ["isEvent","eventType","title","startDate","endDate","confidence"]
      }
    }
  },
  "required": ["events"]
}
```

#### ② プロンプトに明示する除外基準（具体例つき）

Geminiへの指示に以下を必ず含める。

- **イベントの定義**: 「特定の開催日（または明確な期間）を持つ催し物」だけを `isEvent=true` とする。
- **イベントではない（`isEvent=false` / 除外）具体例**:
  - 営業時間・開館時間・受付時間（例: 「県庁が空いている時間 月火水木金」）
  - 施設の常設展示・常設サービス・定例の窓口案内
  - 曜日の繰り返しだけで具体的な日付が無いもの（例: 「毎週水曜」「随時」「平日のみ」）
  - 募集要項・お知らせ・一般的な案内文
- **日付が特定できないものは `startDate` を空にし、`isEvent=false` とする。**
- **過去の終了済みイベントは抽出しない。**

#### ③「0件でよい」の明示（更新なし時の誤抽出防止）

- プロンプトに「**該当するイベントが無ければ `events` は空配列 `[]` を返してよい。無理に抽出しないこと**」と明記する。
- 「何かを出さなければ」という圧力がAIの誤抽出を生むため、0件を正当な結果として許可する。これが「サイト更新なし時の誤登録」の直接対策。

#### ④ サーバー側の二重検証（AIを信じきらない）

Geminiの出力を受け取った後、Lambdaが保存前に機械的に再検証する（AIが `isEvent=true` と言っても鵜呑みにしない）。

| 検証 | 内容 | 不合格時 |
|---|---|---|
| 日付形式 | `startDate`/`endDate` が `YYYY-MM-DD` の実在日付か | 除外、またはタイトルのみ `completeness=partial` |
| 過去日除外 | `endDate` が今日より前でないか | 除外 |
| 定例語チェック | タイトル/説明に「時間」「受付」「窓口」「毎週」「随時」「平日」「営業」等の定例を示す語が無いか | 疑わしければ除外 or partial |
| 確信度しきい値 | `confidence` が基準（例: 0.6）以上か | 下回れば除外 or partial |
| 重複判定 | 既存Eventsと title+startDate が重複しないか。無ければ同じサイトの同じ催し（名前を揃えて同じか一方が他方を含む5文字以上、かつ開始日が同じか、期間の催しで終了日が同じ。1日の催しと期間の催しはまとめない。2026-12-16 追加） | 既存を更新（新規追加しない）。同じ催しが複数あれば最後に更新したものを更新し、残りは `duplicateOf` を付けて非公開（消さない） |
| サイトをまたぐ重複（2026-12-17 追加） | 別の収集元・利用者の掲載に同じ催しが無いか（日程が同じで、市町が同じなら名前が同じか含む、市町が分からなければ名前が同じ） | 載せない・上書きしない（`crossSiteSkipped`）。中止の告知は別の収集元のイベントにも効かせる |
| 外国籍の方向け（2026-12-17 追加） | 題名に「日本語教室」「外国人向け」「在住外国人」「留学生向け」などが無いか（多文化交流のお祭りなど誰でも参加できるものは残す） | 除外（`not_for_locals`）。載っているものは、そのサイトの次の収集で `sourceHidden.reason = excluded` を付けて非公開 |
| 中止・掲載の終了（2026-12-16 追加） | Gemini の `cancelled`、名前の「中止」「延期」（条件つきの「雨天中止」などは除く）。今回返らなかった既存のイベントは、一覧の同じ行の中止・延期、名前が無ければ詳細ページ（404/410・見出しの中止・延期）で判定（`collector/sourceSweep.ts`・`detailPages.ts`） | `sourceHidden` を付けて非公開（消さない）。中止は戻さない。出典から消えたものは、また載れば戻す。半分を超えて消えたら、ページの作りが変わったとみなして隠さない |
| 問い合わせ先の電話（2026-12-16 追加） | 一覧の本文に書かれた番号（Gemini の `contactPhone`。数字が本文に無ければ捨てる）。無ければ詳細ページ（`sourceDetailUrl`。収集元と同じホストだけ）を取得し、「問合先」「申込先」などの後の番号、無ければ「Tel」「電話」の後の番号を規則で選ぶ（`collector/detailPhone.ts`）。代表番号・FAX・一覧のページにもある番号は使わない | 番号なし。詳細ページは14日に1回、1サイト15件まで、1秒あけて取得。一覧が前回と同じでも、公開中のイベントは確かめる。Gemini は呼ばない |
| 必須項目 | 日時・場所・説明が揃うか | 揃えば `completeness=full`、欠ければ `partial`（`missingFields`記録） |

> この4段構えにより、「県庁が空いている時間」型の定例情報の誤登録を、抽出段階（①②③）と保存段階（④）の両方で防ぐ。

### 8.5.8 運営の運用（手動部分の明確化）

| 作業 | 誰が | 内容 |
|---|---|---|
| 収集元サイトの追加/削除 | 運営（手動） | SourceSites に登録。`permissionType` を必ず指定 |
| 層2サイトの許可交渉 | 運営（手動・アプリ外） | 民間サイトへ掲載許可を取り、証跡を `permissionNote` に記録 |
| 収集失敗の確認 | 運営 | ログ/lastResult で失敗サイトを把握し、URL変更等に対応 |

> システムは「許諾区分を記録する欄」と「指定サイトからの収集」を提供するのみ。許可取り交渉そのものは運営の人力作業。

---

## 9. 未確定事項（要判断）

| # | 項目 | 選択肢・補足 |
|---|---|---|
| 1 | イベント収集AIの設計 | **本書 8.5 で確定**（EventBridge Scheduler + Gemini Flash構造化出力、指定サイトのみ、許諾3層、自動発見なし）。抽出スキーマ・除外基準・サーバー検証・コスト設計も 8.5.6〜8.5.7 で確定済み。Bedrock不使用・VPC/NAT不使用を厳守 |
| 2 | 計測の詳細 | 別書 `measurement_spec_v2.md` で定義予定。どのログを取り、どう分析するか |
| 3 | 運営用の承認手段 | 最小構成（メール＋承認API手動）で始めるか、簡易管理画面を作るか |
| 4 | 画像アップロード方式 | S3へ直接（署名付きURL）か、Lambda経由か。コストと実装難易度で判断 |
| 5 | CDKの言語 | TypeScript想定（現行infrastructureもTS）。変更可 |

---

*本書は `screen_spec_v2.md`（フロント）と対になるサーバー側設計。現状分析は `analysis_as_is.md` を参照。*
