import { todayJst } from '../core/dates.js';
import { MUNICIPALITY_NAMES, SOURCE_FETCH_TYPES, SOURCE_PERMISSION_TYPES } from '../core/constants.js';
import { GOOGLE_COORDS_REFRESH_DAYS, googleCoordsAgeDays, type StoredCoords } from '../core/geo.js';
import { municipalityFromText } from '../core/personalization.js';
import { phoneAppearsIn } from '../core/phone.js';
import type { Tables } from '../core/tables.js';
import type { EventRecord, SiteResult, SourceSite } from '../core/types.js';
import { withoutCancelWords } from './cancelWords.js';
import {
  detailDue, inspectDetail, isDetailUrl, isListPage, listRootUrl, newDetailContext, refreshDetails, save, type DetailContext,
} from './detailPages.js';
import { CollectError } from './errors.js';
import { buildCollectedEvent, type EventIndex } from './eventStore.js';
import type { CollectServices } from './services.js';
import { acquire } from './siteCollector.js';
import { hideExcluded, sweepSite } from './sourceSweep.js';
import { validateAll, type ValidEvent } from './validate.js';

// 1サイト分の収集: 取得 → (変わっていれば)AI 抽出 → 検証 → 保存 → 出典から消えた・中止のイベントを隠す。

export interface SiteOutcome {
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
  if (url && /^https?:\/\//i.test(url) && (urlSource === null || urlSource.includes(url)) && !isListPage(url, site)) return url;
  return listRootUrl(site);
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

/** 同じ場所で座標があり、期限(google は21日で更新)までは再利用する。そうでなければ取り直す。 */
async function resolveCoords(
  valid: ValidEvent, existing: EventRecord | undefined, site: SourceSite, services: CollectServices, now: Date,
): Promise<{ coords: StoredCoords | null; coordsTriedAt?: string }> {
  const reusable = existing && existing.locationName === valid.locationName && existing.latitude !== null && existing.longitude !== null
    && (googleCoordsAgeDays(existing, now) ?? 0) < GOOGLE_COORDS_REFRESH_DAYS;
  if (reusable) {
    return {
      coords: { lat: existing.latitude as number, lng: existing.longitude as number, source: existing.coordsSource, placeId: existing.placeId, at: existing.coordsAt },
      coordsTriedAt: existing.coordsTriedAt,
    };
  }
  // この場所は取得を試みて特定できなかった。ページが更新されるたびに再試行(=課金)しない。
  if (existing && existing.locationName === valid.locationName && existing.latitude === null && existing.coordsTriedAt) {
    return { coords: null, coordsTriedAt: existing.coordsTriedAt };
  }
  if (!valid.locationName) return { coords: null, coordsTriedAt: existing?.coordsTriedAt };
  const slug = municipalityFromText(valid.locationName) ?? municipalityFromText(site.name);
  const coords = await services.geocode(valid.locationName, slug ? { municipality: MUNICIPALITY_NAMES[slug] } : undefined);
  return { coords, coordsTriedAt: now.toISOString() };
}

/**
 * 問い合わせ先の電話と、詳細ページで分かった中止・削除。一覧の本文に書かれた番号(Gemini が読んだもの)を先に使う。
 * 無ければ詳細ページの「問合先」「申込先」の番号を規則で選ぶ。詳細ページは見直す時期のときだけ見に行く。
 */
async function resolveDetail(
  fromList: string | null, sourceUrl: string, title: string, existing: EventRecord | undefined, d: DetailContext | null, now: Date,
): Promise<{ contactPhone: string | null; detailCheckedAt?: string; checked: boolean; hidden?: EventRecord['sourceHidden'] }> {
  const sameUrl = existing?.sourceUrl === sourceUrl;
  const keep = {
    contactPhone: fromList ?? (sameUrl ? existing?.contactPhone ?? null : null),
    detailCheckedAt: sameUrl ? existing?.detailCheckedAt : undefined,
    checked: false,
  };
  if (d === null || !isDetailUrl(sourceUrl, d.site)) return keep;
  if (existing ? !detailDue(existing, sameUrl, now) : fromList !== null) return keep;
  const r = await inspectDetail(sourceUrl, title, d);
  if (r.kind === 'skipped') return keep;
  if (r.kind === 'hidden') return { ...keep, detailCheckedAt: r.at, checked: true, hidden: { reason: r.reason, at: r.at } };
  return { contactPhone: fromList ?? r.phone, detailCheckedAt: r.at, checked: true };
}

/**
 * 保存するイベントの非公開の印。中止は戻さない。詳細ページを見たならその結果。
 * 見ていなければ、詳細ページで消えたと分かったものは隠したまま、一覧から消えて隠したものは(また載ったので)戻す。
 */
function nextHidden(
  existing: EventRecord | undefined, detail: { checked: boolean; hidden?: EventRecord['sourceHidden'] }, sourceUrl: string, site: SourceSite,
): EventRecord['sourceHidden'] {
  const prev = existing?.sourceHidden;
  if (prev?.reason === 'cancelled') return prev;
  if (detail.checked) return detail.hidden;
  return prev && isDetailUrl(sourceUrl, site) ? prev : undefined;
}

export async function collectSite(
  site: SourceSite, tables: Tables, services: CollectServices, index: EventIndex, runDeadlineMs: number,
): Promise<SiteOutcome> {
  assertRunnable(site);
  const now = services.now();
  const at = now.toISOString();
  // 後から足した除外の規則(外国籍の方向けなど)に当たる、載っているイベントを隠す。取得の前に行う(取得に失敗しても効かせる)。
  const excluded = await hideExcluded(site, index, tables, now);
  const acquired = await acquire(site, services, todayJst(now));
  if (acquired.kind === 'unchanged') {
    const d = acquired.listText === null ? null : newDetailContext(site, services, acquired.listText, runDeadlineMs);
    const r = await refreshDetails(site, tables, index, acquired.listText, d, now);
    return {
      hash: acquired.hash, changed: false, valid: 0,
      result: {
        status: 'skipped_unchanged', at, eventsAdded: 0, eventsUpdated: 0,
        ...(r.fetched > 0 ? { detailPages: { fetched: r.fetched, phones: r.phones } } : {}),
        ...(r.cancelled + r.removed + excluded > 0 ? { hiddenBySource: { cancelled: r.cancelled, removed: r.removed, excluded } } : {}),
      },
    };
  }

  const listText = acquired.urlSource;
  const { accepted, rejected } = validateAll(acquired.candidates, todayJst(now));
  const d = listText === null ? null : newDetailContext(site, services, listText, runDeadlineMs);
  const touched = new Set<string>();
  const hidden = { cancelled: 0, removed: 0, excluded };
  let added = 0;
  let updated = 0;
  let duplicatesHidden = 0;
  let crossSiteSkipped = 0;
  for (const valid of accepted) {
    const municipality = municipalityFromText(valid.locationName ?? '') ?? municipalityFromText(site.name);
    const match = index.match({
      siteId: site.siteId, title: withoutCancelWords(valid.title), startDate: valid.startDate, endDate: valid.endDate, municipality,
    });
    // 別の収集元・利用者の掲載にすでにある催しは、上書きも追加もしない(先に載せた方を残す。利用者の掲載は運営が承認したもの)。
    if (match?.crossSite) {
      // ただし中止・延期の告知は、別の収集元のイベントにも効かせる(利用者の掲載は掲載者が取り下げる)。
      const other = match.primary;
      if (valid.cancelled && other.source === 'ai_collected' && !other.sourceHidden) {
        await save(tables, index, { ...other, sourceHidden: { reason: 'cancelled', at }, updatedAt: at });
        hidden.cancelled++;
      } else {
        crossSiteSkipped++;
      }
      continue;
    }
    const existing = match?.primary;
    if (valid.cancelled) {
      // 中止・延期の告知。新しくは載せず、同じ催しがあれば隠す。
      for (const e of existing ? [existing, ...(match?.others ?? [])] : []) {
        touched.add(e.eventId);
        if (e.sourceHidden?.reason === 'cancelled') continue;
        await save(tables, index, { ...e, sourceHidden: { reason: 'cancelled', at }, updatedAt: at });
        hidden.cancelled++;
      }
      continue;
    }

    const { coords, coordsTriedAt } = await resolveCoords(valid, existing, site, services, now);
    const sourceUrl = resolveSourceUrl(valid, site, listText);
    const detail = await resolveDetail(resolvePhone(valid, listText), sourceUrl, valid.title, existing, d, now);
    const record = buildCollectedEvent({
      site, valid, sourceUrl, contactPhone: detail.contactPhone, detailCheckedAt: detail.detailCheckedAt, coords, coordsTriedAt, existing, now: at,
    });
    const sourceHidden = nextHidden(existing, detail, sourceUrl, site);
    if (sourceHidden) record.sourceHidden = sourceHidden;
    if (detail.checked && detail.hidden && !existing?.sourceHidden) hidden[detail.hidden.reason]++;
    await save(tables, index, record);
    touched.add(record.eventId);
    // 同じ催しの古いイベントは消さずに非公開にする(予定に入れた人の記録を残すため)。
    for (const dup of match?.others ?? []) {
      await save(tables, index, { ...dup, duplicateOf: record.eventId, updatedAt: at });
      touched.add(dup.eventId);
      duplicatesHidden++;
    }
    if (existing) updated++;
    else added++;
  }
  // 今回 AI が返さなかったイベントが、まだ出典に載っているか(iCal は対象外)。
  if (listText !== null && d !== null) {
    const swept = await sweepSite(site, listText, touched, index, tables, d, now);
    hidden.cancelled += swept.cancelled;
    hidden.removed += swept.removed;
  }
  return {
    hash: acquired.hash,
    changed: true,
    valid: accepted.length,
    result: {
      status: 'success',
      at,
      extracted: acquired.candidates.length,
      rejected: acquired.candidates.length - accepted.length,
      eventsAdded: added,
      eventsUpdated: updated,
      ...(duplicatesHidden > 0 ? { duplicatesHidden } : {}),
      ...(crossSiteSkipped > 0 ? { crossSiteSkipped } : {}),
      ...(hidden.cancelled + hidden.removed + hidden.excluded > 0 ? { hiddenBySource: hidden } : {}),
      ...(d && d.fetched > 0 ? { detailPages: { fetched: d.fetched, phones: d.phones } } : {}),
      ...(rejected.length > 0 ? { reason: summarizeRejections(rejected) } : {}),
    },
  };
}
