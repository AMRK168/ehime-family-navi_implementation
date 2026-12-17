import { SOURCE_PRIORITIES } from './constants.js';
import { todayJst } from './dates.js';
import type { SiteStats, SourcePriority, SourceSite } from './types.js';

// 収集元サイトの優先度と、「今日どのサイトを収集するか」の選び方。すべて純粋関数。
//
// Gemini の無料枠は1日20リクエスト(モデル単位)なので、全サイトを毎日は回せない。
// そこで更新が多く有益なページほど高い頻度で、そうでないページは間隔を空けて順番に回す。

/** 優先度ごとの収集間隔(日)。top は毎日、low は2週に1回。 */
export const PRIORITY_INTERVAL_DAYS: Record<SourcePriority, number> = {
  top: 1,
  high: 4,
  standard: 7,
  low: 14,
};

const RANK: Record<SourcePriority, number> = { top: 0, high: 1, standard: 2, low: 3 };

export const DEFAULT_PRIORITY: SourcePriority = 'standard';

export function isPriority(v: unknown): v is SourcePriority {
  return typeof v === 'string' && (SOURCE_PRIORITIES as readonly string[]).includes(v);
}

export function priorityOf(site: Pick<SourceSite, 'priority'>): SourcePriority {
  return isPriority(site.priority) ? site.priority : DEFAULT_PRIORITY;
}

/** YYYY-MM-DD 同士の日数差(a - b)。 */
function dayDiff(a: string, b: string): number {
  return Math.round((Date.parse(`${a}T00:00:00Z`) - Date.parse(`${b}T00:00:00Z`)) / 86_400_000);
}

/** 前回の収集完了から何日たったか(JSTの日付基準)。未収集は Infinity。 */
export function daysSinceCollected(site: Pick<SourceSite, 'lastCollectedAt'>, today: string): number {
  if (!site.lastCollectedAt) return Number.POSITIVE_INFINITY;
  return dayDiff(today, todayJst(new Date(site.lastCollectedAt)));
}

/** ページの収集間隔の上限(日)。 */
export const MAX_PAGE_INTERVAL_DAYS = 14;

/**
 * n ページ目の収集間隔(日)。サイトの間隔 × n(上限14日)。
 * 一覧は開催日の近い順に並ぶことが多いので、近い催しが載る前のページほど頻繁に読む。
 * 例: top(毎日)のサイトは 1ページ目 毎日・2ページ目 2日ごと・9ページ目 9日ごと(9ページで1日平均 約2.8回)。
 */
export function pageIntervalDays(site: Pick<SourceSite, 'priority'>, page: number): number {
  const base = PRIORITY_INTERVAL_DAYS[priorityOf(site)];
  return page <= 1 ? base : Math.min(MAX_PAGE_INTERVAL_DAYS, base * page);
}

export function isDue(site: Pick<SourceSite, 'priority' | 'lastCollectedAt' | 'page'>, today: string): boolean {
  return daysSinceCollected(site, today) >= pageIntervalDays(site, site.page ?? 1);
}

/** n ページ目の URL。 */
export function pageUrl(site: Pick<SourceSite, 'url' | 'pagination'>, page: number): string {
  return page <= 1 || !site.pagination ? site.url : site.pagination.pattern.replace('{n}', String(page));
}

/**
 * ページ送りのあるサイトを、ページごとの収集の単位に分ける(2ページ目からはサイトの写しに URL と状態を入れる)。
 * siteId はサイトのまま(イベントの sourceSiteId はサイト単位)。
 */
export function expandPages(sites: SourceSite[]): SourceSite[] {
  const out: SourceSite[] = [];
  for (const s of sites) {
    out.push({ ...s, page: 1 });
    if (!s.pagination) continue;
    for (let n = 2; n <= s.pagination.maxPages; n++) {
      const st = s.pageState?.[String(n)];
      out.push({
        ...s, page: n, url: pageUrl(s, n), rootUrl: s.url,
        lastCollectedAt: st?.lastCollectedAt ?? null, lastContentHash: st?.lastContentHash ?? null, lastResult: st?.lastResult ?? null,
      });
    }
  }
  return out;
}

export interface Selection {
  /** 今日処理する順に並べたサイト */
  due: SourceSite[];
  notDue: SourceSite[];
}

/**
 * 収集の間隔に達したサイトを選び、処理順に並べる。
 * 順序: 優先度の高い順 → 予定より遅れている日数が多い順 → 登録の古い順。
 * 前回が失敗・延期のサイトは lastCollectedAt が古いまま残るので、次回は遅れた分だけ先に処理される。
 */
export function selectDue(sites: SourceSite[], today: string): Selection {
  const due: SourceSite[] = [];
  const notDue: SourceSite[] = [];
  for (const s of sites) (isDue(s, today) ? due : notDue).push(s);
  // 未収集(Infinity)は、収集済みのどのサイトよりも「遅れている」扱いにする。
  const NEVER = 1_000_000;
  const overdue = (s: SourceSite) => {
    const days = daysSinceCollected(s, today);
    return (Number.isFinite(days) ? days : NEVER) - pageIntervalDays(s, s.page ?? 1);
  };
  // 呼び出しの上限に当たったときに大事なものから読むため、間隔の短い(=優先度の高いサイトの前のページ)順にする。
  // ページ送りの無いサイトは今まで通り 優先度の順。
  due.sort((a, b) => {
    const byInterval = pageIntervalDays(a, a.page ?? 1) - pageIntervalDays(b, b.page ?? 1);
    if (byInterval !== 0) return byInterval;
    const byRank = RANK[priorityOf(a)] - RANK[priorityOf(b)];
    if (byRank !== 0) return byRank;
    const byOverdue = overdue(b) - overdue(a);
    if (byOverdue !== 0) return byOverdue;
    return a.createdAt.localeCompare(b.createdAt);
  });
  return { due, notDue };
}

/** 完了した収集1回分を実績に加える。 */
export function addToStats(prev: SiteStats | undefined, changed: boolean, validEvents: number): SiteStats {
  const s = prev ?? { runs: 0, changedRuns: 0, eventsSeen: 0 };
  return {
    runs: s.runs + 1,
    changedRuns: s.changedRuns + (changed ? 1 : 0),
    eventsSeen: s.eventsSeen + (changed ? Math.max(0, validEvents) : 0),
  };
}

/** 優先度を見直すのに必要な実績の最低回数。 */
export const MIN_RUNS_FOR_SUGGESTION = 3;

/**
 * 実績から推奨する優先度(目安)。自動では適用しない。運営が PUT /admin/source-sites で決める。
 *  - 更新率 = 内容が変わった回 / 収集回数
 *  - 有益度 = 変わった回あたりの検証済みイベント数
 * 実績が MIN_RUNS_FOR_SUGGESTION 回に満たなければ null(判断材料が足りない)。
 */
export function suggestPriority(stats: SiteStats | undefined): SourcePriority | null {
  if (!stats || stats.runs < MIN_RUNS_FOR_SUGGESTION) return null;
  const changeRate = stats.changedRuns / stats.runs;
  const yieldPerChange = stats.changedRuns > 0 ? stats.eventsSeen / stats.changedRuns : 0;
  if (changeRate >= 0.5 && yieldPerChange >= 3) return 'top';
  if (changeRate >= 0.25 && yieldPerChange >= 1) return 'high';
  if (yieldPerChange >= 1) return 'standard';
  return 'low';
}
