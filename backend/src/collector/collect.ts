import { todayJst } from '../core/dates.js';
import { newId } from '../core/ids.js';
import type { Tables } from '../core/tables.js';
import { MUNICIPALITY_NAMES } from '../core/constants.js';
import { GOOGLE_COORDS_REFRESH_DAYS, googleCoordsAgeDays, type StoredCoords } from '../core/geo.js';
import { municipalityFromText } from '../core/personalization.js';
import { addToStats, selectDue } from '../core/sourcePriority.js';
import type { CollectionFailure, CollectionRun, SiteResult, SourceSite } from '../core/types.js';
import { SOURCE_FETCH_TYPES, SOURCE_PERMISSION_TYPES } from '../core/constants.js';
import { CollectError, errorMessage, QuotaExceededError } from './errors.js';
import { sweepCoordinates } from './coordinates.js';
import { sweepBusinesses } from '../core/businessSweep.js';
import { buildCollectedEvent, EventIndex } from './eventStore.js';
import { phoneAppearsIn } from '../core/phone.js';
import type { CollectServices } from './services.js';
import { acquire } from './siteCollector.js';
import { validateAll, type ValidEvent } from './validate.js';

interface SiteOutcome {
  result: SiteResult;
  hash: string;
  /** 前回から内容が変わっていたか(優先度の見直し用の実績) */
  changed: boolean;
  /** 検証を通ったイベント数 */
  valid: number;
}

/** 詳細URLは http(s) で、(AI抽出の場合)入力テキストに実在するものだけ採用。無ければ収集元サイトのURL。 */
function resolveSourceUrl(valid: ValidEvent, site: SourceSite, urlSource: string | null): string {
  const url = valid.sourceDetailUrl;
  if (url && /^https?:\/\//i.test(url) && (urlSource === null || urlSource.includes(url))) return url;
  return site.url;
}

/** 電話番号は(AI抽出の場合)本文に実際に書かれているものだけ採用。iCal は配信元の値なのでそのまま。 */
function resolvePhone(valid: ValidEvent, urlSource: string | null): string | null {
  if (!valid.contactPhone) return null;
  return urlSource === null || phoneAppearsIn(valid.contactPhone, urlSource) ? valid.contactPhone : null;
}

/** 除外理由の内訳。例: "除外: past×2, recurring_term×1" */
function summarizeRejections(rejected: { reason: string }[]): string {
  const counts = new Map<string, number>();
  for (const r of rejected) counts.set(r.reason, (counts.get(r.reason) ?? 0) + 1);
  return `除外: ${[...counts].map(([reason, n]) => `${reason}×${n}`).join(', ')}`;
}

/** 許諾区分と取得方法が正しく設定されていないサイトは実行しない。 */
function assertRunnable(site: SourceSite): void {
  if (!(SOURCE_PERMISSION_TYPES as readonly string[]).includes(site.permissionType)) {
    throw new CollectError('permission', 'permissionType が未設定または不正のため実行しません');
  }
  if (!(SOURCE_FETCH_TYPES as readonly string[]).includes(site.fetchType)) {
    throw new CollectError('parse', `fetchType が不正です: ${String(site.fetchType)}`);
  }
}

async function collectSite(site: SourceSite, tables: Tables, services: CollectServices, index: EventIndex): Promise<SiteOutcome> {
  assertRunnable(site);
  const now = services.now();
  const acquired = await acquire(site, services, todayJst(now));
  const at = now.toISOString();
  if (acquired.kind === 'unchanged') {
    return { hash: acquired.hash, changed: false, valid: 0, result: { status: 'skipped_unchanged', at, eventsAdded: 0, eventsUpdated: 0 } };
  }

  const { accepted, rejected } = validateAll(acquired.candidates, todayJst(now));
  const rejectedCount = acquired.candidates.length - accepted.length;
  let added = 0;
  let updated = 0;
  for (const valid of accepted) {
    const existing = index.find(valid.title, valid.startDate);
    // 運営承認済みのユーザー掲載は、収集で上書きしない。
    if (existing && existing.source !== 'ai_collected') continue;

    // 同じ場所で座標があり、期限(google は21日で更新)までは再利用する。そうでなければ取り直す。
    const reusable = existing && existing.locationName === valid.locationName && existing.latitude !== null && existing.longitude !== null
      && (googleCoordsAgeDays(existing, now) ?? 0) < GOOGLE_COORDS_REFRESH_DAYS;
    let coords: StoredCoords | null = null;
    let coordsTriedAt = existing?.coordsTriedAt;
    if (reusable) {
      coords = {
        lat: existing.latitude as number,
        lng: existing.longitude as number,
        source: existing.coordsSource,
        placeId: existing.placeId,
        at: existing.coordsAt,
      };
    } else if (existing && existing.locationName === valid.locationName && existing.latitude === null && existing.coordsTriedAt) {
      // この場所は取得を試みて特定できなかった。ページが更新されるたびに再試行(=課金)しない。
    } else if (valid.locationName) {
      const slug = municipalityFromText(valid.locationName) ?? municipalityFromText(site.name);
      coords = await services.geocode(valid.locationName, slug ? { municipality: MUNICIPALITY_NAMES[slug] } : undefined);
      coordsTriedAt = at;
    }

    const record = buildCollectedEvent({
      site,
      valid,
      sourceUrl: resolveSourceUrl(valid, site, acquired.urlSource),
      contactPhone: resolvePhone(valid, acquired.urlSource),
      coords,
      coordsTriedAt,
      existing,
      now: at,
    });
    try {
      await tables.events.put(record);
    } catch (err) {
      throw new CollectError('save', `イベントの保存に失敗: ${errorMessage(err)}`);
    }
    index.set(record);
    if (existing) updated++;
    else added++;
  }
  return {
    hash: acquired.hash,
    changed: true,
    valid: accepted.length,
    result: {
      status: 'success',
      at,
      extracted: acquired.candidates.length,
      rejected: rejectedCount,
      eventsAdded: added,
      eventsUpdated: updated,
      ...(rejected.length > 0 ? { reason: summarizeRejections(rejected) } : {}),
    },
  };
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
  };

  const defer = async (site: SourceSite, reason: string): Promise<void> => {
    run.sitesDeferred = (run.sitesDeferred ?? 0) + 1;
    run.deferred?.push({ siteId: site.siteId, siteName: site.name, reason });
    console.warn(`[collect] 次回に延期: ${site.name} (${site.siteId}) ${reason}`);
    const deferred: SiteResult = { status: 'deferred', at: services.now().toISOString(), reason };
    await tables.sourceSites.put({ ...site, lastResult: deferred }).catch((e: unknown) => {
      console.error(`[collect] ${site.siteId} の延期結果を保存できませんでした: ${errorMessage(e)}`);
    });
  };

  try {
    const usedBefore = await callsUsedToday(tables, today);
    services.setCallLimit(Math.max(0, services.dailyBudget - usedBefore));
    run.callBudget = { limit: services.dailyBudget, usedBefore };

    const enabled = (await tables.sourceSites.scan()).filter((s) => s.enabled);
    const { due, notDue } = selectDue(enabled, today);
    run.sitesNotDue = notDue.length;
    const index = new EventIndex(await tables.events.scan());

    let stopReason: string | null = null;
    let rateStreak = 0;
    for (const site of due) {
      if (!stopReason && services.now().getTime() - startMs > services.maxRunMs) {
        stopReason = `実行時間が上限(${Math.round(services.maxRunMs / 60_000)}分)に達したため、残りは次回に回します`;
        run.stoppedReason = stopReason;
      }
      if (stopReason) {
        await defer(site, stopReason);
        continue;
      }
      try {
        const { result, hash, changed, valid } = await collectSite(site, tables, services, index);
        rateStreak = 0;
        await tables.sourceSites.put({
          ...site,
          lastCollectedAt: result.at,
          lastResult: result,
          lastContentHash: hash,
          stats: addToStats(site.stats, changed, valid),
        });
        run.sitesProcessed++;
        run.sitesSucceeded++;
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
        const failure: CollectionFailure = {
          siteId: site.siteId,
          siteName: site.name,
          stage: err instanceof CollectError ? err.stage : 'save',
          reason: errorMessage(err),
        };
        run.sitesProcessed++;
        run.sitesFailed++;
        run.failures.push(failure);
        const failed: SiteResult = { status: 'failed', at: services.now().toISOString(), reason: `[${failure.stage}] ${failure.reason}` };
        await tables.sourceSites.put({ ...site, lastResult: failed }).catch((e: unknown) => {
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
