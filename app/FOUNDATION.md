# えひめファミリーナビ v2 アプリ土台 (FOUNDATION)

画面を実装する担当は、この文書と [`docs/specs/coding_guidelines_v2.md`](../docs/specs/coding_guidelines_v2.md) を読めば作業できる。
共通部品の中身を変えたくなったら、画面側で回避せず土台担当に相談する。

## 1. 守ること

- 画面から Dio / URL を触らない。必ず repository 経由。
- ユーザーIDは `currentUserIdProvider` だけから取る。
- 色は `Theme.of(context)` か `AppTheme` の定数から取る。`Color(0x...)` を画面に書かない。
- 1ファイル400行以内。重複クラスを作らない。
- Mock層・切替フラグは作らない。接続先は `API_BASE_URL` のみ。
- 遷移は `Navigator` + `MaterialPageRoute`(`AppRouter` を使う。go_router 等は使わない)。
- 個人情報(氏名・メール・電話・住所)を `LocalPrefs` やログ payload に入れない。

## 2. API_BASE_URL と実行時設定(ブラウザ専用)

本アプリは **ブラウザ(Flutter Web)専用**。Android / iOS 向けの設定は持たない。

`lib/core/config/env.dart` が `--dart-define` から読む。既定は `http://localhost:3000`(同じPCのローカルAPI)。

```powershell
flutter run -d chrome                                                  # 既定(localhost:3000)
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000
flutter build web --dart-define=API_BASE_URL=https://xxxx.execute-api.ap-northeast-1.amazonaws.com/prod
```

- API は別オリジンになるため CORS が必要(ローカルAPI・AWS の HTTP API とも設定済み)。
- Google Maps: `web/config.js` の `mapsApiKey` に JavaScript API のキーを入れる。空なら地図検索は案内文を出す(他の機能は動く)。ビルド後は `build/web/config.js` を書き換えるだけで変更できる。
- 地図の上に Flutter のボタン等を置くときは `PointerInterceptor` で包む(HTML要素がクリックを奪うため)。
- 横幅が広いときは `WebFrame`(`app/web_frame.dart`)が最大600pxの中央カラムに収める。

## 3. Provider 一覧

| Provider | 型 | 場所 | 用途 |
|---|---|---|---|
| `currentUserIdProvider` | `Provider<String?>` | `core/session/session_providers.dart` | ゲストのユーザーID。**唯一の取得元**。S-00 完了前だけ null(MainNavigation 以降は non-null) |
| `authStateProvider` | `NotifierProvider<AuthController, AuthState>` | 同上 | `AuthState.userId` / `isAuthenticated`。`notifier.resetAllData()` でデータリセット |
| `analyticsProvider` | `Provider<AnalyticsService>` | `core/analytics/analytics_service.dart` | 行動ログ。`ref.read(analyticsProvider).log(type, payload)` |
| `isBusinessProvider` | `FutureProvider<bool>` | `core/session/business_providers.dart` | この端末(ゲスト)が事業者か(`GET /me/business`)。ゲストが変わると取り直す。失敗は false。true なら「掲載管理」タブが出る。権限が変わったら `ref.invalidate(isBusinessProvider)` |
| `themeModeProvider` | `NotifierProvider<ThemeModeNotifier, ThemeMode>` | 同上 | ライト/ダーク(既定ライト)。`notifier.set(ThemeMode.dark)`。`ThemeMode.system` は保存されずライト扱い |
| `nicknameProvider` | `NotifierProvider<NicknameNotifier, String>` | 同上 | ニックネーム(端末内のみ。空=未設定)。`notifier.set('...')` |
| `localPrefsProvider` | `Provider<LocalPrefs>` | 同上 | SharedPreferences ラッパ。通常は上のProvider経由で使う |
| `mainTabsProvider` | `Provider<List<MainTab>>` | `app/main_navigation_providers.dart` | 現在のタブ一覧 |
| `selectedTabProvider` | `NotifierProvider<SelectedTabNotifier, MainTab>` | 同上 | 選択中タブ。他画面から切替: `ref.read(selectedTabProvider.notifier).select(MainTab.listings)` |
| `eventRepositoryProvider` | `Provider<EventRepository>` | `repositories/repository_providers.dart` | 下記 §5 |
| `reservationRepositoryProvider` | `Provider<ReservationRepository>` | 同上 | |
| `visitRepositoryProvider` | `Provider<VisitRepository>` | 同上 | |
| `submissionRepositoryProvider` | `Provider<SubmissionRepository>` | 同上 | |
| `businessRepositoryProvider` | `Provider<BusinessRepository>` | 同上 | |
| `threadRepositoryProvider` | `Provider<ThreadRepository>` | 同上 | 運営とのやりとり |
| `attributeRepositoryProvider` | `Provider<AttributeRepository>` | 同上 | |
| `threadsProvider` | `FutureProvider<List<ThreadSummary>>` | `features/thread/thread_providers.dart` | 運営とのやりとりの一覧(`GET /me/threads`)。ゲストが変わると取り直す。失敗は空。取り直しは `ThreadsRefresher`(アプリを開いた・「イベント掲載」「掲載管理」タブに切替・ほかのアプリから戻った)とスレッド画面 |
| `threadLastSeenProvider` | `NotifierProvider<ThreadLastSeenNotifier, Map<String, DateTime>>` | 同上 | スレッドごとの「最後に見た日時」(端末内)。`notifier.markSeen(threadId, at)` |
| `unreadThreadIdsProvider` / `hasUnreadSubmitTabProvider` / `hasUnreadListingsTabProvider` | `Provider` | 同上 | 未読のスレッド・タブの赤い点。判定は `isThreadUnread` |
| `threadForEventProvider(eventId)` | `Provider.family<ThreadSummary?, String>` | 同上 | そのイベントのスレッド |
| `logRepositoryProvider` | `Provider<LogRepository>` | 同上 | 通常は使わない(`analyticsProvider` が使う) |

内部用(画面から使わない): `apiDioProvider`(`core/api/api_client.dart`)、`plainDioProvider`(`core/api/plain_dio.dart`。認証なしDio。トークン更新とS3 PUT専用)、`sessionServiceProvider`、`secureStoreProvider`。

## 4. 共通部品の使い方

### 4.1 `EventCard`(`features/common/widgets/event_card.dart`)

```dart
EventCard(event: event, via: AnalyticsVia.keyword)
```

- 日付バッジ・タイトル・場所・カテゴリ・AI収集バッジを表示する一覧用カード。
- 表示時に `event_impression`、タップ時に `event_tap` を記録し、`EventDetailScreen(eventId, via, initialEvent)` へ遷移する。**呼び出し側でログや遷移を書かない。**
- `via` は必須。`AnalyticsVia` の値を渡す: `recommend` `keyword` `map` `date` `list` `home_new`(`schedule` `direct` もある)。
- `Card` のマージン(左右16・上下6)はテーマ由来。`ListView` にそのまま並べてよい。

### 4.2 `AsyncValueView<T>`(`features/common/widgets/async_value_view.dart`)

```dart
AsyncValueView<List<Event>>(
  value: ref.watch(xxxProvider),            // AsyncValue<List<Event>>
  onRetry: () => ref.invalidate(xxxProvider),
  emptyMessage: 'イベントが見つかりませんでした',
  data: (events) => ListView(children: [for (final e in events) EventCard(event: e, via: AnalyticsVia.list)]),
)
```

- loading=中央のインジケータ、error=`ErrorView`(再試行ボタン。`NETWORK` はオフライン表示)、空=アイコン+メッセージ。
- 空判定は既定で `Iterable.isEmpty`。`Paged` など別の型は `isEmpty: (p) => p.items.isEmpty` を渡す。
- `ErrorView(error: e, onRetry: ...)` は単独でも使える。

### 4.3 `ImpressionDetector`(`core/analytics/impression_tracker.dart`)

`EventCard` が内蔵している。`EventCard` を使わない独自カードにだけ付ける。

```dart
ImpressionDetector(eventId: id, via: AnalyticsVia.recommend, child: myCard)
```

同じ State では何度 rebuild しても1回。`IndexedStack` の非表示タブでは記録せず、表示された時点で記録する。スクロールで破棄→再生成された場合は別回として記録する。

### 4.4 日付整形(`features/common/format/date_format.dart`)

`kNoValue`(`—`)、`formatMonthDay`、`formatDateJa`、`formatTimeJa`、`formatDateTimeJa`、`formatEventPeriod(start, end)`、`formatYearMonthJa`。null は `—` を返す。UTC は内部でローカル時刻に直す。

API 用の日付変換は `core/util/date_codec.dart`(`parseDateTime`、`toApiDateTime`、`formatYmd`)。

### 4.5 `AppRouter`(`app/router.dart`)

`push(context, page)`、`openEventDetail(context, eventId:, via:, initialEvent:)`、`openThread(context, threadId:, title:)`(運営とのやりとり)、`openSettings(context)`、`replaceWithMain`、`restartApp(context)`(データリセット後に S-00 へ戻す)。新しい遷移ヘルパはここへ追加する。

### 4.6 エラー処理

repository は失敗を必ず `ApiException(code, message, status)` で投げる。

- `e.code` で分岐し、`e.message` を表示(日本語)。コード: `VALIDATION_ERROR` `UNAUTHORIZED` `FORBIDDEN` `NOT_FOUND` `CONFLICT` `DUPLICATE_RESERVATION` `RATE_LIMITED` `INTERNAL_ERROR` `NETWORK`(通信不可)`INVALID_RESPONSE`(契約と違う応答)。
- `VALIDATION_ERROR` `CONFLICT` `DUPLICATE_RESERVATION` `RATE_LIMITED` はサーバーの `message` を使う(本文に無ければ固定文言)。他は固定の日本語文言。
- 任意の例外から文言だけ欲しいとき: `ApiException.messageOf(error)`。

## 5. Repository メソッド一覧

すべて `Future` で `ApiException` を投げる。モデルは `lib/models/`。

**EventRepository** (`GET /events*`)
- `Future<Paged<Event>> search({String? keyword, String? category, DateTime? dateFrom, DateTime? dateTo, String? bbox, EventSort sort = EventSort.startDate, int limit = 20, String? cursor})`
  - `bbox` は `EventRepository.bboxOf(minLng, minLat, maxLng, maxLat)` で作る。`EventSort { startDate, newest }`。
  - `Paged<T>{items, nextCursor, hasMore}`。次ページは `cursor: paged.nextCursor`。`paged.append(next)` で連結できる。
- `Future<Event> getById(String eventId)`
- `Future<List<Event>> recommend({int limit = 10})`

**ReservationRepository**
- `Future<List<Reservation>> list({String? month})` (`month` は `YYYY-MM`)
- `Future<ReservationReceipt> create({required String eventId, required DateTime reservedDate})` (重複は `DUPLICATE_RESERVATION`)
- `Future<ReservationReceipt> cancel(String reservationId)`

**VisitRepository**
- `Future<List<Visit>> list()`
- `Future<Visit> create({required String eventId, required String via})`
- `Future<void> remove(String visitId)`

**SubmissionRepository**
- `Future<PresignedUpload> presignUpload({required String contentType})`
- `Future<void> uploadImage({required String uploadUrl, required Uint8List bytes, required String contentType})` (Authorization なしの別Dio。presign と同じ contentType を渡す)
- `Future<SubmissionReceipt> submit(EventSubmission submission)`
- 画像あり: `presignUpload` → `uploadImage` → `EventDraft(imageKey: presigned.imageKey)` → `submit`。

**BusinessRepository**(事業者・掲載管理。権限はサーバーがゲスト ID で判定する。コードやヘッダーは送らない)
- `Future<bool> me()` (`GET /me/business`)
- `Future<bool> redeem(String code)` (引き継ぎコード `LINK-XXXX-XXXX`。無効・期限切れは `NOT_FOUND`、失敗が続くと `RATE_LIMITED`)
- `Future<List<Event>> myListings()` (事業者でなければ `FORBIDDEN` → `isBusinessProvider` を invalidate してタブを隠す)
- `Future<Event> updateSchedule(String eventId, SchedulePatch patch)` (期間を縮める・時間・お休みだけ。延ばす/移すは `VALIDATION_ERROR`)
- `Future<Event> withdraw(String eventId)`
- `Future<ListingRequest> createRequest(String eventId, ListingRequestDraft draft)` (変更の申請・相談。応答の `threadId` でスレッド画面へ進む。送った連絡の履歴はスレッドに並ぶ)

**ThreadRepository**(運営とのやりとり。operator_console_spec_v2.md 1.6。見られないスレッドは `NOT_FOUND`)
- `Future<List<ThreadSummary>> list()` (`GET /me/threads`。新しい順。本文なし)
- `Future<List<ThreadMessage>> messages(String threadId)` (古い順)
- `Future<ThreadMessage> send(String threadId, String body)` (1〜1000字。1日30件を超えると `RATE_LIMITED`)

開催日の判定は `core/util/open_days.dart`(`isOpenOn` / `nextOpenDay` / `lastOpenDay` / `isClosedToday` / `hasRecurrenceRule`。backend の `schedule.ts` と同じ規則。`Event.openDates` があればその一覧だけを見る)。
開催日の決め方は `models/event_recurrence.dart`(`EventRecurrence` / `recurrenceLabel`)。保存前の開催日の展開は `core/util/recurrence_dates.dart`(`expandOpenDates`。backend の `recurrence.ts` と同じ規則)、次回の開催日などの表示文は `features/common/format/recurrence_format.dart`。
時間・お休みの表示文は `features/common/format/schedule_format.dart`(`hoursText` / `closedText`)。料金帯は `models/price_band.dart`。

**AttributeRepository**
- `Future<void> save(UserAttribute attribute)`

**LogRepository**
- `Future<void> send(List<LogEntry> entries)` (直接は使わない)

認証(`AuthRepository`)は `SessionService` が内部で使う。画面は触らない。

## 6. 行動ログ(`analyticsProvider`)

```dart
ref.read(analyticsProvider).log(AnalyticsEvents.searchPerformed, {
  AnalyticsKeys.method: 'keyword',
  AnalyticsKeys.hasKeyword: true,
  AnalyticsKeys.resultCount: 12,
});
```

- eventType は `AnalyticsEvents.*`(measurement_spec 2.1 の18種)、payload キーは `AnalyticsKeys.*` のみ。それ以外は debug で assert エラー、release では捨てる。値は String / num / bool のみ。
- 電話番号・氏名・メール・住所に当たるキーは存在しないので渡せない。
- 10件または30秒でまとめて `POST /logs`(最大50件)。失敗は保持して再送。アプリが非アクティブになったら flush。ユーザー操作は止まらない。
- 画面IDは `AnalyticsScreens.*`。

**誰が何のログを書くか**

| ログ | 担当 |
|---|---|
| `app_open`(起動/復帰) | 土台が自動記録 |
| `screen_view`(メイン5〜6タブ) | `MainNavigation` が自動記録(S-01/S-07/S-12/S-13/S-09/S-11) |
| `event_impression` / `event_tap` | `EventCard` が自動記録 |
| `screen_view`(上記以外: S-02〜S-06, S-08, S-14, S-15。S-10 は廃止) | 各画面が `initState` 等で1回記録 |
| `event_detail_view` `reservation_*` `visit_*` `search_performed` `schedule_opened` `submission_*` `business_linked` `listing_edited` `attribute_set` `locked_page_view` `alt_app_launch` | 各機能の画面担当 |

`via` は一覧→詳細→予約→来訪まで一貫して引き回す(`EventDetailScreen.via`)。

## 7. 暫定スタブ(担当が本物に置き換える)

先頭に `// STUB: 別担当が実装する。シグネチャは変更しない` と書いてある。**ファイルパスとクラス名・コンストラクタを変えずに中身を差し替える**。置換したらその行は消す。

| ファイル | クラス / コンストラクタ | 想定担当 |
|---|---|---|
| `features/home/home_screen.dart` | `HomeScreen extends ConsumerWidget` / `const HomeScreen({super.key})` | ホーム・検索担当 |
| `features/schedule/schedule_screen.dart` | `ScheduleScreen({super.key})` | スケジュール担当 |
| `features/locked/group_locked_screen.dart` | `GroupLockedScreen({super.key})` | 封鎖ページ担当 |
| `features/locked/localens_locked_screen.dart` | `LocaLensLockedScreen({super.key})` | 封鎖ページ担当 |
| `features/submission/event_submit_screen.dart` | `EventSubmitScreen({super.key})` | 掲載担当 |
| `features/submission/my_listings_screen.dart` | `MyListingsScreen({super.key})` | 掲載担当 |
| `features/event_detail/event_detail_screen.dart` | `EventDetailScreen({super.key, required String eventId, String via = 'direct', Event? initialEvent})` | 詳細担当 |
| `features/settings/settings_screen.dart` | `SettingsScreen({super.key})` | 設定担当 |

注意:
- **AppBar は `MainNavigation` が持つ**(ホームタブのみ「えひめファミリーナビ」+設定アイコン)。5〜6タブ内の画面(Home / Schedule / Locked / EventSubmit / MyListings)は、自前の `AppBar` を付けなくてよい。付ける場合は他タブと見た目を揃える。
- `MainNavigation` は `Scaffold` の中で `IndexedStack` を使う。タブ画面が `Scaffold` を持つのは問題ない。
- タブ画面は `IndexedStack` で常に生成される。**初回データ取得は表示されたとき(タブ選択時)に行いたい場合**は `TickerMode.valuesOf(context).enabled` を見る。単純な `FutureProvider` の watch ならそのままでよい。
- `EventDetailScreen`、`SettingsScreen` はタブ外で push される(AppBar を自分で持つ)。
- 設定画面のデータリセット: `await ref.read(authStateProvider.notifier).resetAllData(); AppRouter.restartApp(context);`
- 引き継ぎコードの入力成功: `ref.invalidate(isBusinessProvider)` → 掲載管理タブが自動で出る。必要なら `selectedTabProvider.notifier.select(MainTab.listings)`。

## 8. ディレクトリ(土台が作ったもの)

```
lib/
  main.dart                       ProviderScope + MaterialApp(ja_JP, テーマ)
  app/        theme.dart  bootstrap.dart  router.dart  main_navigation.dart  main_navigation_providers.dart
  core/
    config/   env.dart
    api/      api_client.dart(apiDio)  plain_dio.dart  auth_interceptor.dart  api_error.dart  api_response.dart
    storage/  secure_storage.dart  local_prefs.dart  prefs_providers.dart
    session/  session_service.dart  session_providers.dart
    analytics/ analytics_service.dart  analytics_events.dart  impression_tracker.dart
    util/     date_codec.dart  open_days.dart
  models/     event  event_schedule  price_band  reservation  visit  event_submission  listing_request  thread  user_attribute  paged  auth_tokens  log_entry
  repositories/ (§5) + repository_providers.dart
  features/
    startup/  startup_screen.dart  startup_providers.dart
    common/   widgets/(event_card, async_value_view, error_view, date_badge, ai_collected_badge)  format/date_format.dart
    home/ schedule/ locked/ submission/ event_detail/ settings/   ← スタブ(§7)
    thread/   thread_screen.dart  thread_providers.dart  thread_messages_notifier.dart  threads_refresher.dart  widgets/   運営とのやりとり
```

## 9. 認証の動き(参考)

- 起動(S-00): 保存済み refreshToken で `/auth/refresh` → サーバーが4xxで拒否したら `/auth/guest` で再発行。ネットワーク断・5xxでは再発行せず再試行画面を出す(ユーザーの同一性を失わないため)。
- 通常API: `AuthInterceptor` が Bearer を付与。401 なら更新して元リクエストを1回だけ再試行。並行401でも更新は1本。更新できなければ `UNAUTHORIZED` を投げる。
- 更新中にゲストが再発行されると `currentUserIdProvider` の値も新しい userId に変わる。

## 10. 追加した依存と判断

追加依存は無し(指定のリストのみ)。`cupertino_icons` はテンプレート由来で未使用のため外した。
`flutter_riverpod` は `^2.6.1`(3.x ではなく 2.x 系)。
