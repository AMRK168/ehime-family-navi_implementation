# 収集元サイトの精査報告(2026-11-10)

対象: 愛媛県「県内市町情報」 https://www.pref.ehime.jp/page/14990.html(更新日 2023年10月3日。20市町の公式・観光・イベント等へのリンク集)
結論: **オンラインカジノ・アダルト・詐欺系の語句は、中身を確認できた全ページで見つかりませんでした。** ただし、リンク切れ・内容が合わないページが多く、**3つのドメインは中身を確認できていません**。登録は下記「推奨候補」から選ぶ形を提案します。

## 1. 精査の方法

| 区分 | 内容 |
|---|---|
| 対象 | 県ページの表にある 公式・観光・イベント(53件)、SNS・動画・キャラクター列(自治体系の約30件)、公式トップから見つけた代替イベントページ(19件)。YouTube / Facebook 等の大手サービスは対象外 |
| 取得 | 1URLにつき1回、間隔1.5秒、`robots.txt` を確認。ログイン・入力・投稿は一切していない |
| 判定項目 | HTTP状態 / リダイレクト先ドメインが元と同じか(乗っ取り・失効ドメイン対策)/ ページタイトルが市町名と合うか / 日本語の本文量 / カジノ・アダルト・スパム語(「カジノ」「スロット」「ブックメーカー」「オンカジ」「入金不要」「出会い系」等)/ meta refresh・JS転送 / robots.txt / イベントらしい記述(日付・「開催」等) |
| 抽出テスト | 候補19ページを一時領域に取り込み、Gemini で抽出できるか試した(アプリのデータには入れていない) |

## 2. 検出された問題

### 2.1 カジノ等の語句
- 検出なし。誤検出が2件だけ(東温市「ドローン撮影」の「ローン」、宇和島市のメニュー「融資」)。いずれも正常な内容。
- 乗っ取りの兆候(ドメイン変更、タイトルと市町名の不一致、転送)も、到達できたページでは**なし**。
- あなたの記憶にあるカジノのページは、今回の確認範囲では再現できませんでした。**中身を確認できなかった3ドメイン(下記2.3)か、以前のリンク先だった可能性**がありますが、確認はできていません。

### 2.2 動作しないページ(HTTP 404)
| 市町 | 県ページの項目 | URL | 代替(同じ自治体ドメインで確認済み) |
|---|---|---|---|
| 新居浜市 | イベント | http://www.city.niihama.lg.jp/soshiki/chiiki/event.html | https://www.city.niihama.lg.jp/calendar/ |
| 西条市 | イベント | https://www.city.saijo.ehime.jp/soshiki/citypromo/event-annual.html | https://www.city.saijo.ehime.jp/soshiki/citypromo/event-annual12.html または https://www.city.saijo.ehime.jp/soshiki/list5-1.html |
| 砥部町 | イベント | https://www.town.tobe.ehime.jp/life/sub/12/28/ | https://www.town.tobe.ehime.jp/calendar.html |
| 上島町 | 観光 | https://www.town.kamijima.lg.jp/site/kanko/ | (なし。イベントは https://www.town.kamijima.lg.jp/calendar/) |
| 鬼北町 | 観光 | https://www.town.kihoku.ehime.jp/life/4/33/ | (イベントは県記載の /calendar/ が有効) |
| 砥部町 | 観光(tobe-kanko.jp) | http://www.tobe-kanko.jp/ | なし(Cloudflare 経由で 404。サイトの実体が不明) |
| 砥部町 / 鬼北町 / 西予市 | キャラ・SNS列 | 各404 | 対象外 |

### 2.3 中身を確認できなかったもの
| URL | 県ページの項目 | 状態 |
|---|---|---|
| http://www.seiyo1400.jp/ | 西予市 観光 | DNSは解決するが接続が切断/タイムアウト。サーバー停止か、この環境からの遮断か不明 |
| http://www.seibou.jp/ | 西予市 キャラクター | 同上(同じIPアドレス) |
| http://mo-ni.net/ | 宇和島市 キャラクター | 同上 |
| https://www.kuma-kanko.com/ | 久万高原町 観光 | `www` 付きは証明書不一致でエラー。`https://kuma-kanko.com/`(www無し)は正常に表示(久万高原町観光協会) |

→ 上の3ドメインは **登録しない**。中身が見えないため安全と言えません。

### 2.4 その他
- 県の「イベント情報」列が空の市町: 四国中央市、上島町、東温市、西予市、内子町、伊方町、松野町(久万高原町はトップページ)。公式トップページから見つけた一覧ページを代替候補にした。
- 県ページの更新日は2023年10月。リンク切れが多いのは更新が止まっているためと思われる。県の担当課に伝えると、将来の更新で直る可能性がある。

## 3. 推奨候補

### 3.1 登録を推奨(自治体の公式ドメイン。`permissionType: public`)

県ページの記載は「県記載」、公式トップから見つけた代替は「代替」と記す。**「抽出」は Gemini 抽出テストの結果**(後述のとおり無料枠の上限で多くが未評価)。

| # | 市町 | URL | 由来 | fetchType | 精査結果 | 抽出テスト |
|---|---|---|---|---|---|---|
| 1 | 今治市 | https://www.city.imabari.ehime.jp/event/ | 県記載(httpsへ転送) | html | 200 / robots制限なし / 「今月のイベント情報」 | 未評価(上限) |
| 2 | 新居浜市 | https://www.city.niihama.lg.jp/calendar/ | 代替 | html | 200 / robots無し | **4件抽出**(祭・講演会・企画展。2件は場所欠落でpartial) |
| 3 | 西条市 | https://www.city.saijo.ehime.jp/soshiki/list5-1.html | 代替(月別の event-annual12 は期間が過ぎると古くなるため、一覧を採用) | html | 200 / robots制限なし | 未評価(上限) |
| 4 | 松山市 | https://www.city.matsuyama.ehime.jp/kanko/event/calendar/calendar.html | 県記載 | html | 200 / robots無し / 「2026年11月カレンダー(イベント情報一覧)」 | 未評価(上限) |
| 5 | 伊予市 | https://www.city.iyo.lg.jp/cgi-bin/event_cal_multi/calendar.cgi | 県記載 | html | 200 / 本文が短い(694字) | 未評価(上限) |
| 6 | 東温市 | https://www.city.toon.ehime.jp/rss/10/list7.xml | 代替 | feed(RSS) | 200 / 「イベント・募集」のRSS | 未評価(上限) |
| 7 | 久万高原町 | https://www.kumakogen.jp/soshiki/list7-1.html | 代替 | html | 200 | 未評価(上限) |
| 8 | 松前町 | https://www.town.masaki.ehime.jp/life/4/25/ | 県記載 | html | 200 / 「イベント情報」 | 未評価(上限) |
| 9 | 砥部町 | https://www.town.tobe.ehime.jp/calendar.html | 代替 | html | 200 | 未評価(上限) |
| 10 | 宇和島市 | https://www.city.uwajima.ehime.jp/calendar/ | 県記載 | html | 200 / 本文が大きい(約1.1万字、日付98件) | 未評価(上限) |
| 11 | 大洲市 | https://www.city.ozu.ehime.jp/soshiki/list6-1.html | 県記載 | html | 200 / 「イベント・行事」 | 未評価(上限) |
| 12 | 西予市 | https://www.city.seiyo.ehime.jp/kakuka/seisaku_kikaku/seisakusuishin/ibennto/index.html | 代替 | html | 200 | 未評価(上限) |
| 13 | 内子町 | https://www.town.uchiko.ehime.jp/soshiki/list8-1.html | 代替 | html | 200 | 未評価(上限) |
| 14 | 伊方町 | https://www.town.ikata.ehime.jp/site/event/ | 代替 | html | 200 | 未評価(上限) |
| 15 | 鬼北町 | https://www.town.kihoku.ehime.jp/calendar/ | 県記載 | html | 200 / 日付30件 | 未評価(上限) |
| 16 | 愛南町 | https://www.town.ainan.ehime.jp/kanko/list.html | 県記載 | html | 200 / 「観光物産・イベント情報」 / robots制限なし | 未評価(上限) |
| 17 | 上島町 | https://www.town.kamijima.lg.jp/calendar/ | 代替 | html | 200 | **3件抽出(いずれも健診・子育てクラブ)**。イベントと呼べるか要判断 |

補足:
- 八幡浜市は県記載の `.../category/bunya/kanko/`(観光・物産)がイベント一覧ではないため、一覧ページを特定できず**候補から外した**。四国中央市・松野町も県のイベント列が無く、自治体ドメイン内の一覧を見つけられなかった。
- 上記の抽出テストで「未評価」とした16件は、Gemini の1日上限(4章)に当たったため、**抽出の精度はまだ確認できていない**。URLが安全・到達可能であることだけを確認した。

### 3.2 県の許可が及ぶか確認が必要(自治体ではない団体のサイト。`permitted` 相当)
いずれも 200 で正常、禁止語なし、タイトルも内容と合う。ただし運営者は観光協会などで、**県が「このページの情報は使ってよい」と言った範囲にリンク先の外部サイトが含まれるかは不明**です。県に確認し、許可の証跡(日付・担当者・連絡方法)を `permissionNote` に残してから登録してください。

| 市町 | URL | 運営者(サイト表記) | robots |
|---|---|---|---|
| 四国中央市 | http://www.shikochu-kankou.jp/ | 四国中央市観光協会 | `/calendar/action~...` 等を禁止(カレンダー本体は取得不可) |
| 宇和島市 | https://www.uwajima.org/ | うわじま観光ガイド | `/.shared/` 等のみ |
| 八幡浜市 | https://yawatahama-kankou.com | 八幡浜市観光物産情報サイト | `/wp/wp-admin/` のみ |
| 内子町 | https://www.we-love-uchiko.jp/ | 内子町観光体験グルメ情報 | `/wp-admin/` のみ |
| 松野町 | https://matsuno-kankou.com/ | 森の国まつの(松野町公式観光情報サイト) | `/wp/wp-admin/` のみ |
| 久万高原町 | https://kuma-kanko.com/(**www無し**) | 久万高原町観光協会 | 未確認 |

### 3.3 登録しない
- 2.2 の404、2.3 の到達不能、SNS・動画・キャラクター列(イベント情報ではない)。

## 4. 実運用に関わる発見(Gemini の無料枠)と、その対応(2026-11-10 実装済み)

収集テストで **Gemini の無料枠が1日20リクエスト(モデル単位)** であることが分かりました。エラー内容は「Generate content requests per day limit exceeded on Free Tier ... limit: 20」。設計書の「1日 約250件」は現在の無料枠には当てはまりません。精査テストでは19サイトに51回呼び出し、16サイトが上限エラーになりました(旧実装は上限エラーでも再試行していたため)。

プロジェクトオーナーと Gemini の相談結果(無料枠のまま、サイトを絞らず優先度で間隔を変える+処理側の改修)に沿って、次を実装しました。

| 項目 | 実装 |
|---|---|
| 優先度 | top=毎日 / high=4日に1回 / standard=週1回 / low=2週に1回。実行時に間隔が過ぎたサイトだけを、優先度 → 遅れの大きい順に処理 |
| 429 | 再試行しない。日次上限・呼び出し上限・時間切れは、そのサイトと残りを「延期」にして止め、翌日に回す。短時間の上限は、そのサイトだけ延期して続行(3回続いたら止める) |
| 間隔 | Gemini 呼び出しの最小間隔 3秒(`GEMINI_MIN_INTERVAL_MS`) |
| 日次の上限 | 1日18回(`GEMINI_DAILY_BUDGET`)。当日すでに使った回数を差し引くので、手動の再実行でも超えない |
| 記録 | 延期は失敗に数えず、`lastResult.status="deferred"` と実行記録の `deferred[]`・`stoppedReason` に理由つきで残る |
| 見直し | 収集実績(更新率・有益度)から `suggestedPriority` を出す(3回未満は null。自動では変えない) |
| 除外 | 健診・検診・健康診査・予防接種・納税・申請手続のタイトルを除外。子育てサロン・親子教室は残す |

`npm run plan-schedule` で17サイトの見通しを確認できます(全サイトが毎回AI呼び出しになる最悪ケース)。初日は全サイトが未収集なので17回、その後は 1日5〜12回で、21日間の平均は7.4回です。上限18に対して余裕があります。

初期の優先度は**暫定**です。2026-11-10 時点のページの規模(掲載件数)と自治体の規模からの見立てで、更新頻度の実測ではありません。実績がたまったら `suggestedPriority` を見て見直してください。

| 優先度 | サイト |
|---|---|
| top(5) | 松山市、今治市、宇和島市、新居浜市、西条市 |
| high(5) | 大洲市、東温市(RSS)、鬼北町、愛南町、伊予市 |
| standard(6) | 松前町、砥部町、久万高原町、西予市、内子町、伊方町 |
| low(1) | 上島町 |

## 5. 登録状況
- 3.1 の17件は `backend/data/source-sites.json` にまとめ、ローカルに登録済み(`npm run register-sites -- --local`)。ただし西条市は、月ごとのURL(`event-annual12.html`)が期間が過ぎると古くなるため、安定した一覧 `list5-1.html` に差し替えた。AWS への登録は、デプロイ後に `--api` で行う。
- 3.2 の外部団体6件は `backend/data/source-sites.pending.json` に分けた(県の許可確認待ち)。
- 実在サイトでの抽出精度は、Gemini の枠が回復してから 1回収集して確認する(未実施)。