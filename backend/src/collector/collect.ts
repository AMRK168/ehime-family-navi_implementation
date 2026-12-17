import { todayJst } from '../core/dates.js';
import { newId } from '../core/ids.js';
import type { Tables } from '../core/tables.js';
import { addToStats, expandPages, selectDue } from '../core/sourcePriority.js';
import type { CollectionFailure, CollectionRun, PageState, SiteResult, SourceSite } from '../core/types.js';
import { sweepBusinesses } from '../core/businessSweep.js';
import { collectSite } from './collectSite.js';
import { sweepCoordinates } from './coordinates.js';
import { CollectError, errorMessage, QuotaExceededError } from './errors.js';
import { EventIndex } from './eventStore.js';
import type { CollectServices } from './services.js';

/** 記録に出す名前(2ページ目からは「(nページ目)」を付ける)。 */
function unitName(unit: SourceSite): string {
  return (unit.page ?? 1) <= 1 ? unit.name : `${unit.name}(${unit.page}ページ目)`;
}

/**
 * 収集の単位(サイトの1ページ)の結果を保存する。1ページ目はサイトの項目、2ページ目からは pageState に入れる。
 * 同じ実行で同じサイトの複数ページを書くので、保存の直前に読み直す。
 */
async function saveUnit(
  tables: Tables, unit: SourceSite, patch: Partial<Pick<SourceSite, 'lastCollectedAt' | 'lastContentHash' | 'stats'>> & { lastResult: SiteResult },
): Promise<void> {
  const { page: _drop, rootUrl: _root, ...current } = (await tables.sourceSites.get(unit.siteId)) ?? unit;
  if ((unit.page ?? 1) <= 1) {
    await tables.sourceSites.put({ ...current, ...patch });
    return;
  }
  const key = String(unit.page);
  const prev: PageState = current.pageState?.[key] ?? { lastCollectedAt: null, lastContentHash: null, lastResult: null };
  const next: PageState = {
    lastCollectedAt: patch.lastCollectedAt ?? prev.lastCollectedAt,
    lastContentHash: patch.lastContentHash ?? prev.lastContentHash,
    lastResult: patch.lastResult,
  };
  await tables.sourceSites.put({ ...current, pageState: { ...current.pageState, [key]: next } });
}

/** 当日(JST)に、これまでの実行で使った Gemini 呼び出し回数。手動の再実行で日次の枠を超えないために数える。 */
async function callsUsedToday(tables: Tables, today: string): Promise<number> {
  const runs = await tables.collectionRuns.scan();
  return runs
    .filter((r) => todayJst(new Date(r.startedAt)) === today)
    .reduce((sum, r) => sum + (r.geminiCalls ?? 0), 0);
}

/** 短時間の上限(rate)がこの回数続いたら、実行全体を止める。 */
const MAX_CONSECUTIVE_RATE_LIMITS = 3;
/** 一時的な失敗のサイトを試し直す前に待つ時間(混雑が収まるのを待つ)。 */
const RETRY_DELAY_MS = 30_000;

/**
 * 収集の間隔(優先度)に達した enabled サイトを、優先度の高い順に処理する。
 * - 1サイトの失敗は記録して次へ進む。
 * - Gemini の上限(日次・自前の呼び出し上限・時間切れ)に当たったサイトは「延期」として記録し、
 *   日次・呼び出し上限・時間切れのときは残りのサイトも取得せず延期にする。再試行はしない。
 * - 延期・失敗したサイトは lastCollectedAt を更新しないので、次回は遅れた分だけ先に処理される。
 * 結果は collectionRuns と sourceSites に残す。
 */
export async function runCollection(tables: Tables, services: CollectServices): Promise<CollectionRun> {
  const startMs = services.now().getTime();
  const today = todayJst(services.now());
  const run: CollectionRun = {
    runId: newId('run'),
    startedAt: services.now().toISOString(),
    finishedAt: '',
    sitesProcessed: 0,
    sitesSucceeded: 0,
    sitesFailed: 0,
    eventsAdded: 0,
    eventsUpdated: 0,
    failures: [],
    geminiCalls: 0,
    sitesDeferred: 0,
    deferred: [],
    sitesNotDue: 0,
    stoppedReason: null,
    retried: [],
  };

  const defer = async (site: SourceSite, reason: string): Promise<void> => {
    run.sitesDeferred = (run.sitesDeferred ?? 0) + 1;
    run.deferred?.push({ siteId: site.siteId, siteName: unitName(site), reason });
    console.warn(`[collect] 次回に延期: ${site.name} (${site.siteId}) ${reason}`);
    const deferred: SiteResult = { status: 'deferred', at: services.now().toISOString(), reason };
    await saveUnit(tables, site, { lastResult: deferred }).catch((e: unknown) => {
      console.error(`[collect] ${site.siteId} の延期結果を保存できませんでした: ${errorMessage(e)}`);
    });
  };

  try {
    const usedBefore = await callsUsedToday(tables, today);
    services.setCallLimit(Math.max(0, services.dailyBudget - usedBefore));
    run.callBudget = { limit: services.dailyBudget, usedBefore };

    const enabled = (await tables.sourceSites.scan()).filter((s) => s.enabled);
    // ページ送りのあるサイトは、ページごとに間隔と順番を決める(後ろのページほど間隔を空ける)。
    const { due, notDue } = selectDue(expandPages(enabled), today);
    run.sitesNotDue = notDue.length;
    const index = new EventIndex(await tables.events.scan());

    let stopReason: string | null = null;
    let rateStreak = 0;
    // 一時的な失敗(Gemini の混雑など)のサイトは、その回の最後に1回だけ試し直す。上限(予算)はそのまま効く。
    const queue = due.map((site) => ({ site, retry: false }));
    let waitedForRetry = false;
    for (let qi = 0; qi < queue.length; qi++) {
      const { site, retry } = queue[qi]!;
      // 試し直しの前に1度だけ待つ(混雑が収まるのを待つ)。時間切れ・上限は下の判定でそのまま効く。
      if (retry && !waitedForRetry && !stopReason) {
        waitedForRetry = true;
        await (services.sleep ?? ((ms: number) => new Promise<void>((r) => setTimeout(r, ms))))(RETRY_DELAY_MS);
      }
      if (!stopReason && services.now().getTime() - startMs > services.maxRunMs) {
        stopReason = `実行時間が上限(${Math.round(services.maxRunMs / 60_000)}分)に達したため、残りは次回に回します`;
        run.stoppedReason = stopReason;
      }
      if (stopReason) {
        await defer(site, stopReason);
        continue;
      }
      try {
        const { result, hash, changed, valid } = await collectSite(site, tables, services, index, startMs + services.maxRunMs);
        rateStreak = 0;
        await saveUnit(tables, site, {
          lastCollectedAt: result.at,
          lastResult: result,
          lastContentHash: hash,
          ...((site.page ?? 1) <= 1 ? { stats: addToStats(site.stats, changed, valid) } : {}),
        });
        run.sitesProcessed++;
        run.sitesSucceeded++;
        if (retry) run.retried?.push({ siteId: site.siteId, siteName: site.name, ok: true });
        run.eventsAdded += result.eventsAdded ?? 0;
        run.eventsUpdated += result.eventsUpdated ?? 0;
      } catch (err) {
        if (err instanceof QuotaExceededError) {
          await defer(site, err.message);
          rateStreak = err.blocksRun ? rateStreak : rateStreak + 1;
          if (err.blocksRun) {
            stopReason = `前のサイトで上限に達したため、残りは次回に回します: ${err.message}`;
          } else if (rateStreak >= MAX_CONSECUTIVE_RATE_LIMITS) {
            stopReason = `短時間の上限が${MAX_CONSECUTIVE_RATE_LIMITS}回続いたため、残りは次回に回します`;
          }
          if (stopReason) run.stoppedReason = stopReason;
          continue;
        }
        if (!retry && err instanceof CollectError && err.temporary) {
          console.warn(`[collect] 一時的な失敗のため、最後にもう1回試します: ${site.name} ${errorMessage(err)}`);
          queue.push({ site, retry: true });
          continue;
        }
        const failure: CollectionFailure = {
          siteId: site.siteId,
          siteName: unitName(site),
          stage: err instanceof CollectError ? err.stage : 'save',
          reason: errorMessage(err),
        };
        if (retry) run.retried?.push({ siteId: site.siteId, siteName: site.name, ok: false });
        run.sitesProcessed++;
        run.sitesFailed++;
        run.failures.push(failure);
        const failed: SiteResult = { status: 'failed', at: services.now().toISOString(), reason: `[${failure.stage}] ${failure.reason}` };
        await saveUnit(tables, site, { lastResult: failed }).catch((e: unknown) => {
          console.error(`[collect] ${site.siteId} の失敗結果を保存できませんでした: ${errorMessage(e)}`);
        });
      }
    }
    // 座標の保守(Google の座標は28日で更新/削除、未取得の補完)。失敗しても収集の結果には影響させない。
    try {
      run.coordinates = await sweepCoordinates(tables, services.geocode, services.now());
    } catch (err) {
      console.error(`[collect] 座標の保守に失敗しました: ${errorMessage(err)}`);
    }
    // 1年使われていない事業者の権限を外す。
    try {
      run.businesses = await sweepBusinesses(tables, services.now());
    } catch (err) {
      console.error(`[collect] 事業者の権限の確認に失敗しました: ${errorMessage(err)}`);
    }
  } finally {
    run.finishedAt = services.now().toISOString();
    run.geminiCalls = services.geminiCalls();
    await tables.collectionRuns.put(run);
    console.log(
      `[collect] 完了: 成功${run.sitesSucceeded} 失敗${run.sitesFailed} 延期${run.sitesDeferred} 対象外${run.sitesNotDue} ` +
        `追加${run.eventsAdded} 更新${run.eventsUpdated} Gemini呼び出し${run.geminiCalls}回`,
    );
  }
  return run;
}
