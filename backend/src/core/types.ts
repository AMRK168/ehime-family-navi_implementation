// api_contract_v2.md / backend_spec_v2.md / requirements.md 6章に準拠した型。

export type EventSource = 'ai_collected' | 'user_submitted';
export type Completeness = 'full' | 'partial';
export type EventPublishStatus = 'pending' | 'approved' | 'published';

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
  listerCode?: string;
  /** phonePublishAllowed=true の掲載のみ存在する。 */
  contactPhone?: string;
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
  startDate: string;
  endDate: string;
  locationName: string;
  description: string;
  imageKey: string | null;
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
  listerCode?: string;
  approvedAt?: string;
}

export interface ListerCode {
  code: string;
  ownerEventIds: string[];
  issuedAt: string;
  revoked: boolean;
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
  /** 当日(JST)の Gemini 呼び出し上限と、この実行の開始前に使った回数。 */
  callBudget?: { limit: number; usedBefore: number };
}

export interface CollectionDeferred {
  siteId: string;
  siteName: string;
  reason: string;
}
