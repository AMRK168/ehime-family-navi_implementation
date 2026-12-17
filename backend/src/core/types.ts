// api_contract_v2.md / backend_spec_v2.md / requirements.md 6章 / business_listing_spec_v2.md に準拠した型。
import type { PriceBand } from './price.js';
import type { Recurrence } from './recurrence.js';
import type { Hours } from './schedule.js';

export type { PriceBand, Hours, Recurrence };

export type EventSource = 'ai_collected' | 'user_submitted';
/** 非公開の理由。cancelled = 中止・延期、removed = 出典から消えた(ページが無い)、excluded = 後から足した除外の規則に当たった。 */
export type SourceHiddenReason = 'cancelled' | 'removed' | 'excluded';
export type Completeness = 'full' | 'partial';
/** withdrawn = 掲載者が取り下げた(非公開)。掲載期間(expiresAt)の終了は状態を変えずに日付で判定する。 */
export type EventPublishStatus = 'pending' | 'approved' | 'published' | 'withdrawn';

/** DynamoDB / ローカルJSON に保存するイベント。API出力は eventView.ts で整形する。 */
export interface EventRecord {
  eventId: string;
  title: string;
  description: string | null;
  locationName: string | null;
  latitude: number | null;
  longitude: number | null;
  startDate: string | null;
  endDate: string | null;
  category: string | null;
  imageKey: string | null;
  imageUrl: string | null;
  source: EventSource;
  sourceSiteId: string | null;
  sourceUrl: string | null;
  displayDeadline: string | null;
  completeness: Completeness;
  missingFields: string[];
  submissionStatus?: EventPublishStatus;
  /** 料金帯。無ければ unknown(AI 収集)。 */
  priceBand?: PriceBand;
  /** 開催時間。無ければ時間未定(AI 収集)。 */
  hours?: Hours;
  /** 期間内のお休みの日(YYYY-MM-DD)。 */
  closedDates?: string[];
  /** 時間の補足(60字以内)。 */
  hoursNote?: string | null;
  /** 開催日の決め方(利用者の掲載のみ)。無ければ期間中毎日。 */
  recurrence?: Recurrence;
  /** 実際の開催日の一覧(recurrence・時間・お休みから展開。昇順)。無ければ期間内の毎日。 */
  openDates?: string[];
  /** 事前の予約が必要か。null / 無し = 不明(AI 収集)。 */
  reservationRequired?: boolean | null;
  /** 掲載した事業者(利用者の掲載のみ)。編集の権限の判定に使う。API には出さない。 */
  ownerBusinessId?: string;
  /** 運営が承認した日時。 */
  approvedAt?: string;
  /** このイベントを作った申請(= 運営とのやりとりのスレッド ID)。 */
  submissionId?: string;
  /** 掲載の最終日(JST の YYYY-MM-DD。承認日 + LISTING_MAX_DAYS)。過ぎたら非公開。 */
  expiresAt?: string;
  withdrawnAt?: string;
  /** 掲載した事業者が停止・失効している(非公開)。事業者を再開すると外す。 */
  businessSuspended?: boolean;
  /** 掲載: phonePublishAllowed=true のときだけ。AI 収集: 一覧の本文か詳細ページに書かれた問い合わせ先の番号。 */
  contactPhone?: string;
  /** AI 収集: 問い合わせ先の電話を詳細ページで探した日時(見つからなくても入れる。毎回取りに行かないため)。 */
  detailCheckedAt?: string;
  /** AI 収集: 同じ催しの別のイベント(eventId)の重複として非公開にした。 */
  duplicateOf?: string;
  /**
   * AI 収集: 出典で中止(cancelled)・掲載の終了(removed)が分かったので非公開にした(2026-12-16)。
   * 中止は戻さない。掲載の終了は、出典にまた載れば次の収集で外れる。
   */
  sourceHidden?: { reason: SourceHiddenReason; at: string };
  /** 掲載した事業者のホームページ(任意)。 */
  websiteUrl?: string | null;
  /** 市町の識別子(MUNICIPALITIES)。おすすめの「お住まいの市町」判定に使う。収集時は場所または収集元の名前から、承認時は場所から決める。 */
  municipality?: string;
  /** 座標の出どころ。google のものは coordsAt から30日以内しか持てない。manual(運営指定)・gsi は期限なし。 */
  coordsSource?: 'google' | 'gsi' | 'manual';
  /** 座標を取得した日時(ISO)。 */
  coordsAt?: string;
  /** 座標の取得を試みた日時。失敗(場所が特定できない)でも入れて、毎回の再試行(=課金)を避ける。 */
  coordsTriedAt?: string;
  /** Google の place_id。 */
  placeId?: string;
  collectedAt?: string;
  createdAt: string;
  updatedAt?: string;
}

export interface Guest {
  userId: string;
  createdAt: string;
  lastSeenAt: string;
  /** 引き継ぎコードの入力失敗の記録(総当たり対策)。 */
  linkFailures?: { count: number; since: string };
}

export interface Reservation {
  userId: string;
  reservationId: string;
  eventId: string;
  eventTitle: string;
  reservedDate: string;
  status: 'active' | 'cancelled';
  createdAt: string;
  cancelledAt?: string;
}

export interface Visit {
  userId: string;
  visitId: string;
  eventId: string;
  via: string | null;
  visitedAt: string;
}

export interface EventDraft {
  title: string;
  /** YYYY-MM-DD */
  startDate: string;
  /** YYYY-MM-DD */
  endDate: string;
  locationName: string;
  description: string;
  imageKey: string | null;
  priceBand: PriceBand;
  hours: Hours;
  closedDates: string[];
  hoursNote: string | null;
  recurrence: Recurrence;
  /** recurrence から展開した開催日(申請の時点)。 */
  openDates: string[];
  /** 事前の予約が必要か(旧い申請画面の申請は null)。 */
  reservationRequired: boolean | null;
  /** 事業者のホームページ(任意。http/https)。 */
  websiteUrl?: string | null;
}

export type SubmissionStatus = 'received' | 'approved' | 'rejected' | 'published';

export interface Submission {
  submissionId: string;
  eventDraft: EventDraft;
  /** 運営確認用の連絡先。属性・ログとは結合しない。 */
  applicantContact: string;
  phonePublishAllowed: boolean;
  status: SubmissionStatus;
  submittedByUserId: string;
  createdAt: string;
  eventId?: string;
  /** 承認のときに紐づけた事業者。 */
  businessId?: string;
  approvedAt?: string;
  /** 再申請のとき、元のイベント。 */
  previousEventId?: string;
  // ---- 運営とのやりとり(operator_console_spec_v2.md 1章)。スレッドの ID は submissionId ----
  lastMessageAt?: string;
  /** 運営・システムの最後のメッセージ(事業者側の未読の判定) */
  lastOperatorMessageAt?: string;
  /** 申請者・事業者の最後のメッセージ(運営側の未読の判定) */
  lastApplicantMessageAt?: string;
  operatorReadAt?: string;
  rejectReason?: string;
  rejectedAt?: string;
}

export type ThreadMessageFrom = 'applicant' | 'operator' | 'system';
export type ThreadMessageKind = 'text' | 'request' | 'status';

/** スレッドのメッセージ(pk threadId = submissionId、sk messageId = `{createdAt}_{乱数}`)。 */
export interface ThreadMessage {
  threadId: string;
  messageId: string;
  from: ThreadMessageFrom;
  kind: ThreadMessageKind;
  body: string;
  requestId?: string;
  createdByUserId?: string;
  createdAt: string;
}

/** 事業者アカウント(business_listing_spec_v2.md 4章)。 */
export interface Business {
  businessId: string;
  /** 運営の管理用。公開しない。 */
  name: string;
  /** 運営からの連絡先。公開しない。権限の失効時に消す。 */
  contactPhone: string | null;
  /** 権限を持つゲスト ID。 */
  memberUserIds: string[];
  /** suspended = 運営が停止(メンバーは残す。再開できる)/ revoked = 1年使われず失効(メンバーと連絡先を消す)。 */
  status: 'active' | 'suspended' | 'revoked';
  createdAt: string;
  /** メンバーの最後の利用日時(ゲストの lastSeenAt の最大)。 */
  lastActiveAt: string;
  revokedAt?: string;
  suspendedAt?: string;
}

/** 引き継ぎコード(1回だけ使える。期限つき)。 */
export interface BusinessLink {
  code: string;
  businessId: string;
  createdAt: string;
  expiresAt: string;
  usedAt?: string;
  usedByUserId?: string;
}

export type ListingRequestType = 'change' | 'consult';
export type ListingRequestStatus = 'open' | 'applied' | 'rejected' | 'answered';

/** 変更の申請で変えられる項目。 */
export interface ListingChanges {
  title?: string;
  locationName?: string;
  description?: string;
  priceBand?: PriceBand;
  hoursNote?: string | null;
  reservationRequired?: boolean;
  /** null で消す。 */
  websiteUrl?: string | null;
  startDate?: string;
  endDate?: string;
}

/** 掲載者から運営への連絡(変更の申請・相談)。 */
export interface ListingRequest {
  requestId: string;
  businessId: string;
  eventId: string;
  type: ListingRequestType;
  changes?: ListingChanges;
  message: string | null;
  status: ListingRequestStatus;
  createdByUserId: string;
  createdAt: string;
  resolvedAt?: string;
  /** 運営からのひとこと(見送りの理由など)。掲載者に見せる。 */
  operatorNote?: string | null;
}

export interface FamilyComposition {
  adults?: number;
  children?: number;
  childAgeBands?: string[];
}

export interface UserAttributes {
  userId: string;
  familyComposition?: FamilyComposition;
  ageBand?: string;
  municipality?: string;
  interestCategories?: string[];
  updatedAt: string;
}

export interface LogItem {
  logId: string;
  userId: string;
  eventType: string;
  payload: Record<string, unknown>;
  clientTime: string | null;
  createdAt: string;
  /** 事業者のメンバーが送ったログ。実証実験の集計から外す。 */
  isBusiness?: boolean;
}

export type FetchType = 'feed' | 'html';
export type PermissionType = 'public' | 'permitted' | 'feed';
export type SourcePriority = 'top' | 'high' | 'standard' | 'low';

/** 収集の実績。優先度の見直し材料(sourcePriority.ts の suggestPriority)。完了した収集(成功・変更なし)だけ数える。 */
export interface SiteStats {
  runs: number;
  /** 前回から内容が変わっていた回数 */
  changedRuns: number;
  /** 変更があった回で、検証を通ったイベント数の合計 */
  eventsSeen: number;
}

export interface SiteResult {
  /** deferred = 上限(Gemini の日次上限・自前の呼び出し上限・時間切れ)で今回は処理せず、次回に回した */
  status: 'success' | 'skipped_unchanged' | 'failed' | 'deferred';
  at: string;
  extracted?: number;
  rejected?: number;
  eventsAdded?: number;
  eventsUpdated?: number;
  /** 同じ催しの重複として非公開にした件数。 */
  duplicatesHidden?: number;
  /** 別の収集元・利用者の掲載にすでにあったので載せなかった件数。 */
  crossSiteSkipped?: number;
  /** 出典で中止・掲載の終了が分かって、または除外の規則に当たって非公開にした件数。 */
  hiddenBySource?: { cancelled: number; removed: number; excluded?: number };
  /** 問い合わせ先の電話を探しに詳細ページを取得した件数と、番号が見つかった件数。 */
  detailPages?: { fetched: number; phones: number };
  reason?: string;
}

export interface SourceSite {
  siteId: string;
  name: string;
  url: string;
  fetchType: FetchType;
  permissionType: PermissionType;
  permissionNote: string;
  enabled: boolean;
  /** 未設定は standard として扱う。 */
  priority?: SourcePriority;
  stats?: SiteStats;
  /** 最後に「収集を完了した」日時。失敗・延期では更新しない(次回の収集で最優先に近い扱いになる)。 */
  lastCollectedAt: string | null;
  lastResult: SiteResult | null;
  lastContentHash: string | null;
  createdAt: string;
  /**
   * ページ送り(2026-12-17)。1ページ目は url、2ページ目からは pattern の {n} をページ番号にした URL。
   * 後ろのページほど間隔を空けて読む(sourcePriority.ts の pageIntervalDays)。
   */
  pagination?: SitePagination;
  /** 2ページ目からの収集の状態(キーはページ番号)。1ページ目はサイトそのものの項目。 */
  pageState?: Record<string, PageState>;
  /** 収集の実行中だけ使う: 何ページ目か(保存しない)。 */
  page?: number;
  /** 収集の実行中だけ使う: ページ送りの単位で url を書き換えたときの、元の url(1ページ目。保存しない)。 */
  rootUrl?: string;
}
export interface SitePagination {
  /** 例: https://www.ehime-kirakira.com/event/page/{n}/ */
  pattern: string;
  /** 読む最後のページ(2〜20)。 */
  maxPages: number;
}
export interface PageState {
  lastCollectedAt: string | null;
  lastContentHash: string | null;
  lastResult: SiteResult | null;
}

export interface CollectionFailure {
  siteId: string;
  siteName: string;
  stage: 'permission' | 'robots' | 'fetch' | 'parse' | 'extract' | 'save';
  reason: string;
}

export interface CollectionRun {
  runId: string;
  startedAt: string;
  finishedAt: string;
  sitesProcessed: number;
  sitesSucceeded: number;
  sitesFailed: number;
  eventsAdded: number;
  eventsUpdated: number;
  failures: CollectionFailure[];
  geminiCalls: number;
  /** 上限に当たって次回に回したサイト(失敗ではない)。 */
  sitesDeferred?: number;
  deferred?: CollectionDeferred[];
  /** 今回は収集の間隔に満たないため対象外にしたサイト数。 */
  sitesNotDue?: number;
  /** 実行を途中で打ち切った理由。打ち切っていなければ null。 */
  stoppedReason?: string | null;
  /** 座標の保守の結果(取り直し・期限切れで削除・未取得の補完)。 */
  coordinates?: { refreshed: number; cleared: number; filled: number; skipped: number };
  /** 事業者の権限の確認の結果(1年使われていない事業者の失効)。 */
  businesses?: { checked: number; revoked: number };
  /** 一時的な失敗(Gemini の混雑など)で、その回の最後に試し直したサイトと結果。 */
  retried?: { siteId: string; siteName: string; ok: boolean }[];
  /** 当日(JST)の Gemini 呼び出し上限と、この実行の開始前に使った回数。 */
  callBudget?: { limit: number; usedBefore: number };
}

export interface CollectionDeferred {
  siteId: string;
  siteName: string;
  reason: string;
}
