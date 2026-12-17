import { jstDateOf, todayJst } from '../core/dates.js';
import type { Tables } from '../core/tables.js';
import type { EventRecord, SourceHiddenReason, SourceSite } from '../core/types.js';
import { saysCancelled, withoutCancelWords } from './cancelWords.js';
import { detailDue, inspectDetail, isDetailUrl, save, type DetailContext } from './detailPages.js';
import type { EventIndex } from './eventStore.js';
import { excludedByTitle, titleCore } from './validate.js';

// 一覧のページを読み直したあと、前からあるイベントが今も出典に載っているかを確かめる(2026-12-16)。
// 中止・延期の告知、出典から消えたイベントはアプリから隠す(sourceHidden)。消さない(予定に入れた人の記録を残す)。
//
// AI は毎回すべての催しを返すとは限らないので、「今回 AI が返さなかった」だけでは隠さない。
// - 一覧のページに名前が残っている → そのまま(同じ行に「中止」「延期」があれば中止として隠す)
// - 名前が無い → 詳細ページを見る。404/410 なら掲載の終了、見出しに中止・延期があれば中止。ページがあれば残す
//   (お知らせの一覧から押し出されただけのことがあるため)
// - 名前が無く、詳細ページも無い → 掲載の終了

/** 一度にこれより多く「掲載の終了」になるなら、ページの作りが変わったとみなして今回は隠さない。 */
const MAX_REMOVED_SHARE = 0.5;
const MIN_FOR_SHARE_GUARD = 3;
/** 照合に使う名前の最短の長さ(短すぎると別の文に含まれてしまう)。 */
const MIN_CORE_CHARS = 4;

export interface ListLine {
  /** 照合用の形(丸括弧の中は外すが、「(中止)」のような印は残す)。 */
  text: string;
  /** 中止・延期の印も外した名前の形。 */
  core: string;
}

/** 一覧の本文を行ごとに照合用の形にする。 */
export function listLines(listText: string): ListLine[] {
  return listText.split('\n').map((line) => {
    const plain = line.replace(/\[https?:[^\]]*\]/g, '').normalize('NFKC').replace(/\(([^()]*)\)/g, (_m, inner: string) => (saysCancelled(inner) ? inner : ''));
    return { text: titleCore(plain), core: titleCore(withoutCancelWords(plain)) };
  });
}

/**
 * 一覧のページでのイベントの様子。present = 名前がある、cancelled = 同じ行に中止・延期、absent = 名前が無い。
 * 行が名前を含むか、行の名前が十分長くイベントの名前に含まれる(「ピップスおはなし会」と「【図書館】ピップスおはなし会」)とき、その行とみなす。
 */
export function listStatus(lines: ListLine[], title: string): 'present' | 'cancelled' | 'absent' {
  const core = titleCore(withoutCancelWords(title));
  if (core.length < MIN_CORE_CHARS) return 'present';
  const minPart = Math.max(6, Math.ceil(core.length * 0.6));
  const hits = lines.filter((l) => l.text.includes(core) || (l.core.length >= minPart && core.includes(l.core)));
  if (hits.length === 0) return 'absent';
  return hits.some((l) => saysCancelled(l.text)) ? 'cancelled' : 'present';
}

/**
 * そのサイトの公開中の AI イベントで、今の除外の規則(題名: 行政サービス・外国籍の方向け)に当たるものを隠す。
 * 規則を後から足したとき、すでに載っているものにも効かせるため。返り値は隠した件数。
 */
export async function hideExcluded(site: SourceSite, index: EventIndex, tables: Tables, now: Date): Promise<number> {
  const at = now.toISOString();
  let n = 0;
  for (const e of index.collectedBy(site.siteId)) {
    if (e.sourceHidden || !excludedByTitle(e.title)) continue;
    await save(tables, index, { ...e, sourceHidden: { reason: 'excluded', at }, updatedAt: at });
    n++;
  }
  return n;
}

/**
 * 今回の収集で更新しなかった、そのサイトの公開中のイベントを確かめる。
 * touched: 今回更新・非公開にしたイベントの ID。
 */
export async function sweepSite(
  site: SourceSite, listText: string, touched: Set<string>, index: EventIndex, tables: Tables, d: DetailContext, now: Date,
): Promise<{ cancelled: number; removed: number }> {
  const today = todayJst(now);
  const lines = listLines(listText);
  // ページ送りのあるサイトは、1回に1ページしか読まず、催しはページの間を移る。
  // 「このページに無い」は消えたことにならないので、詳細ページで確かめられたもの(404・中止)だけを隠す。
  const partial = site.pagination !== undefined;
  const live = index.collectedBy(site.siteId).filter((e) => !touched.has(e.eventId) && !e.sourceHidden && (jstDateOf(e.endDate) ?? '') >= today);
  const decisions: { e: EventRecord; reason: SourceHiddenReason; at: string; checkedAt?: string }[] = [];
  const at = now.toISOString();
  for (const e of live) {
    const status = listStatus(lines, e.title);
    if (status === 'present') continue;
    if (status === 'cancelled') {
      decisions.push({ e, reason: 'cancelled', at });
      continue;
    }
    if (!isDetailUrl(e.sourceUrl, site)) {
      if (!partial) decisions.push({ e, reason: 'removed', at });
      continue;
    }
    if (partial && !detailDue(e, true, now)) continue;
    const r = await inspectDetail(e.sourceUrl, e.title, d);
    if (r.kind === 'hidden') decisions.push({ e, reason: r.reason, at: r.at, checkedAt: r.at });
  }
  const removed = decisions.filter((x) => x.reason === 'removed');
  if (live.length >= MIN_FOR_SHARE_GUARD && removed.length > live.length * MAX_REMOVED_SHARE) {
    console.warn(`[collect] ${site.name}: ${live.length}件中${removed.length}件が出典に見当たりません。ページの作りが変わった可能性があるため、今回は隠しません`);
    decisions.splice(0, decisions.length, ...decisions.filter((x) => x.reason !== 'removed'));
  }
  for (const x of decisions) {
    const record: EventRecord = { ...x.e, sourceHidden: { reason: x.reason, at: x.at }, updatedAt: at };
    if (x.checkedAt) record.detailCheckedAt = x.checkedAt;
    await save(tables, index, record);
  }
  return {
    cancelled: decisions.filter((x) => x.reason === 'cancelled').length,
    removed: decisions.filter((x) => x.reason === 'removed').length,
  };
}
