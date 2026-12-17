import { jstDateOf, todayJst } from '../core/dates.js';
import { phoneAppearsIn } from '../core/phone.js';
import type { Tables } from '../core/tables.js';
import type { EventRecord, SourceHiddenReason, SourceSite } from '../core/types.js';
import { saysCancelled, withoutCancelWords } from './cancelWords.js';
import { phoneDigitsIn, pickInquiryPhone } from './detailPhone.js';
import { CollectError, errorMessage } from './errors.js';
import type { EventIndex } from './eventStore.js';
import { htmlToText } from './htmlToText.js';
import type { CollectServices } from './services.js';
import { titleCore } from './validate.js';

// 各イベントの詳細ページ(sourceUrl)を見に行く処理(2026-12-16)。HTTP の取得だけで Gemini は使わない。
// - 問い合わせ先の電話を選ぶ(detailPhone.ts)
// - ページが消えた(404/410)・見出しに中止・延期とある → アプリから隠す(sourceHidden)

/** 詳細ページを見直すまでの日数。 */
const DETAIL_RECHECK_DAYS = 14;
/** 開催が近い(14日以内)イベントは、中止を早く知るため2日ごとに見直す。 */
const DETAIL_RECHECK_DAYS_SOON = 2;
const SOON_DAYS = 14;
/** 1サイトで詳細ページを取りに行く最大件数(相手のサイトの負荷と実行時間のため)。 */
const MAX_DETAIL_PAGES_PER_SITE = 15;
/** 詳細ページを続けて取るときの間隔。 */
const DETAIL_FETCH_GAP_MS = 1000;
/** 実行時間の上限のこれだけ手前からは、詳細ページを取りに行かない。 */
const DETAIL_DEADLINE_MARGIN_MS = 90_000;
/** 見出しとして中止・延期を探す行の長さの上限(本文の長い段落は見ない)。 */
const HEADING_MAX_CHARS = 150;

/** 一覧のページ(1ページ目と、ページ送りの各ページ)か。 */
export function isListPage(url: string, site: SourceSite): boolean {
  if (url === site.url || url === listRootUrl(site)) return true;
  const p = site.pagination?.pattern;
  if (!p) return false;
  const [head, tail] = p.split('{n}') as [string, string];
  return url.startsWith(head) && url.endsWith(tail) && /^\d+$/.test(url.slice(head.length, url.length - tail.length));
}

/** そのサイトの一覧の1ページ目(ページ送りの各ページを読んでいても、出典はこちらにする。ページの中身は日々ずれるため)。 */
export function listRootUrl(site: SourceSite): string {
  return site.rootUrl ?? site.url;
}

/** 詳細ページとして取りに行ってよい URL か。収集元と同じホストで、一覧のページそのものでないこと。 */
export function isDetailUrl(url: string | null, site: SourceSite): url is string {
  if (!url || isListPage(url, site)) return false;
  try {
    return new URL(url).host === new URL(site.url).host;
  } catch {
    return false;
  }
}

export interface DetailContext {
  site: SourceSite;
  services: CollectServices;
  /** 一覧のページの番号(サイト共通の代表番号など)。詳細ページで選ばない。 */
  listPhones: Set<string>;
  deadlineMs: number;
  fetched: number;
  phones: number;
}

export function newDetailContext(site: SourceSite, services: CollectServices, listText: string, runDeadlineMs: number): DetailContext {
  return { site, services, listPhones: phoneDigitsIn(listText), deadlineMs: runDeadlineMs - DETAIL_DEADLINE_MARGIN_MS, fetched: 0, phones: 0 };
}

export type DetailResult =
  | { kind: 'ok'; phone: string | null; at: string }
  | { kind: 'hidden'; reason: Exclude<SourceHiddenReason, 'excluded'>; at: string }
  /** 上限・時間切れで今回は見に行かなかった、または取得に失敗した(前回のまま)。 */
  | { kind: 'skipped' };

/** 詳細ページの見出し(ページの題名と、催しの名前を含む短い行)に中止・延期の告知があるか。 */
export function detailSaysCancelled(detailText: string, title: string): boolean {
  const core = titleCore(withoutCancelWords(title));
  const lines = detailText.normalize('NFKC').split('\n');
  const headings = [lines[0] ?? '', ...lines.filter((l) => l.length <= HEADING_MAX_CHARS && core.length >= 4 && titleCore(l).includes(core))];
  return headings.some((l) => saysCancelled(l));
}

/** 詳細ページを1回見る。上限・時間切れなら skipped。 */
export async function inspectDetail(url: string, title: string, d: DetailContext): Promise<DetailResult> {
  if (d.fetched >= MAX_DETAIL_PAGES_PER_SITE || d.services.now().getTime() > d.deadlineMs) return { kind: 'skipped' };
  if (d.fetched > 0) await new Promise((r) => setTimeout(r, DETAIL_FETCH_GAP_MS));
  d.fetched++;
  const at = () => d.services.now().toISOString();
  try {
    const page = await d.services.fetchPage(url);
    const text = htmlToText(page.body, page.url);
    if (detailSaysCancelled(text, title)) return { kind: 'hidden', reason: 'cancelled', at: at() };
    const phone = pickInquiryPhone(text, d.listPhones);
    if (phone) d.phones++;
    return { kind: 'ok', phone, at: at() };
  } catch (err) {
    if (err instanceof CollectError && (err.httpStatus === 404 || err.httpStatus === 410)) return { kind: 'hidden', reason: 'removed', at: at() };
    console.warn(`[collect] 詳細ページを取得できませんでした(前回のまま): ${url} ${errorMessage(err)}`);
    return { kind: 'skipped' };
  }
}

/** 詳細ページを見直す時期か。開催が近いものは短い間隔で見る。 */
export function detailDue(e: Pick<EventRecord, 'startDate' | 'detailCheckedAt'>, sameUrl: boolean, now: Date): boolean {
  if (!sameUrl || !e.detailCheckedAt) return true;
  const today = todayJst(now);
  const start = jstDateOf(e.startDate) ?? today;
  const soon = (new Date(`${start}T00:00:00Z`).getTime() - new Date(`${today}T00:00:00Z`).getTime()) / 86_400_000 <= SOON_DAYS;
  const ageDays = (now.getTime() - new Date(e.detailCheckedAt).getTime()) / 86_400_000;
  return ageDays >= (soon ? DETAIL_RECHECK_DAYS_SOON : DETAIL_RECHECK_DAYS);
}

/**
 * 一覧のページが前回と同じで AI を呼ばなかったサイトでも、公開中のイベントの詳細ページを見直す
 * (電話・中止・ページの削除)。一覧が変わるまで電話や中止が反映されない、を避けるため。
 */
export async function refreshDetails(
  site: SourceSite, tables: Tables, index: EventIndex, listText: string | null, d: DetailContext | null, now: Date,
): Promise<{ fetched: number; phones: number; cancelled: number; removed: number }> {
  const out = { fetched: 0, phones: 0, cancelled: 0, removed: 0 };
  if (listText === null || d === null) return out;
  const today = todayJst(now);
  for (const e of index.collectedBy(site.siteId)) {
    if (e.sourceHidden || (jstDateOf(e.endDate) ?? '') < today || !isDetailUrl(e.sourceUrl, site) || !detailDue(e, true, now)) continue;
    const r = await inspectDetail(e.sourceUrl, e.title, d);
    if (r.kind === 'skipped') continue;
    const record: EventRecord = { ...e, detailCheckedAt: r.at };
    if (r.kind === 'hidden') {
      record.sourceHidden = { reason: r.reason, at: r.at };
      out[r.reason]++;
    } else if (r.phone) {
      record.contactPhone = r.phone;
    } else if (!(e.contactPhone && phoneAppearsIn(e.contactPhone, listText))) {
      delete record.contactPhone;
    }
    await save(tables, index, record);
  }
  out.fetched = d.fetched;
  out.phones = d.phones;
  return out;
}

export async function save(tables: Tables, index: EventIndex, record: EventRecord): Promise<void> {
  try {
    await tables.events.put(record);
  } catch (err) {
    throw new CollectError('save', `イベントの保存に失敗: ${errorMessage(err)}`);
  }
  index.set(record);
}
