import { daysBetween, eventSpan, isRealDate } from './dates.js';
import { badRequest } from './http.js';
import { nextOpenDay } from './schedule.js';
import type { EventRecord } from './types.js';

/** 全角半角(NFKC)・大小文字を揃える。 */
export function normalizeText(s: string): string {
  return s.normalize('NFKC').toLowerCase().trim();
}

/** 空白区切りの全語が title / description / locationName / category のいずれかに部分一致(AND)。 */
export function matchesKeyword(e: EventRecord, keyword: string): boolean {
  const tokens = normalizeText(keyword).split(/\s+/).filter(Boolean);
  if (tokens.length === 0) return true;
  const haystack = normalizeText([e.title, e.description, e.locationName, e.category].filter(Boolean).join('\n'));
  return tokens.every((t) => haystack.includes(t));
}

export interface Bbox {
  minLng: number;
  minLat: number;
  maxLng: number;
  maxLat: number;
}

/** minLng,minLat,maxLng,maxLat */
export function parseBbox(raw: string): Bbox {
  const parts = raw.split(',').map((s) => Number(s.trim()));
  const [minLng, minLat, maxLng, maxLat] = parts;
  if (
    parts.length !== 4 || parts.some((n) => !Number.isFinite(n)) ||
    minLng! > maxLng! || minLat! > maxLat! ||
    Math.abs(minLat!) > 90 || Math.abs(maxLat!) > 90 || Math.abs(minLng!) > 180 || Math.abs(maxLng!) > 180
  ) {
    throw badRequest('bbox は minLng,minLat,maxLng,maxLat の形式で指定してください');
  }
  return { minLng: minLng!, minLat: minLat!, maxLng: maxLng!, maxLat: maxLat! };
}

/** 緯度経度が null のイベントは範囲外として扱う。 */
export function inBbox(e: EventRecord, b: Bbox): boolean {
  if (e.latitude === null || e.longitude === null) return false;
  return e.latitude >= b.minLat && e.latitude <= b.maxLat && e.longitude >= b.minLng && e.longitude <= b.maxLng;
}

export interface EventFilter {
  keyword?: string;
  category?: string;
  dateFrom?: string;
  dateTo?: string;
  bbox?: Bbox;
}

export function parseFilter(q: Record<string, string>): EventFilter {
  const filter: EventFilter = {};
  if (q.keyword?.trim()) filter.keyword = q.keyword;
  if (q.category?.trim()) filter.category = q.category.trim();
  for (const key of ['dateFrom', 'dateTo'] as const) {
    const v = q[key];
    if (v === undefined || v === '') continue;
    if (!isRealDate(v)) throw badRequest(`${key} は YYYY-MM-DD で指定してください`);
    filter[key] = v;
  }
  if (filter.dateFrom && filter.dateTo && filter.dateFrom > filter.dateTo) {
    throw badRequest('dateFrom は dateTo 以前で指定してください');
  }
  if (q.bbox) filter.bbox = parseBbox(q.bbox);
  return filter;
}

/**
 * 日付条件。dateFrom/dateTo のどちらも無ければ終了済みイベントを除外する(開催日不明は残す)。
 * 指定があれば開催期間が範囲と重なるものだけ(開催日不明は除外)。
 */
function matchesDate(e: EventRecord, f: EventFilter, today: string): boolean {
  const span = eventSpan(e.startDate, e.endDate);
  // 開催日(期間内で、定休日・お休みの日でない日)が範囲に1日以上あるもの(business_listing_spec_v2.md 3.4)。
  if (!f.dateFrom && !f.dateTo) return span === null || nextOpenDay(e, today) !== null;
  if (!span) return false;
  return nextOpenDay(e, f.dateFrom ?? span.start, f.dateTo) !== null;
}

export function matchesFilter(e: EventRecord, f: EventFilter, today: string): boolean {
  if (f.keyword && !matchesKeyword(e, f.keyword)) return false;
  if (f.category && normalizeText(e.category ?? '') !== normalizeText(f.category)) return false;
  if (f.bbox && !inBbox(e, f.bbox)) return false;
  return matchesDate(e, f, today);
}

/** startDate 昇順(開催日不明は末尾)。同値は eventId で安定化。 */
export function compareByStartDate(a: EventRecord, b: EventRecord): number {
  const sa = eventSpan(a.startDate, a.endDate)?.start ?? '9999-99-99';
  const sb = eventSpan(b.startDate, b.endDate)?.start ?? '9999-99-99';
  return sa.localeCompare(sb) || a.eventId.localeCompare(b.eventId);
}

/**
 * 「行ける日」の近い順。基準日(日付検索なら dateFrom、無ければ今日)より前に始まった開催中のイベントは、基準日に始まるものとして扱う。
 * 同じ日なら開催期間の短いものを先にする(その日だけの催しを、何か月も続く展示より上に出すため)。
 * 単純な startDate 順だと、9月から続く展示が今日の催しより上に並び、終わったイベントに見えた(2026-12-01 の指摘)。
 */
export function compareByUpcoming(anchor: string): (a: EventRecord, b: EventRecord) => number {
  const key = (e: EventRecord): [string, number] => {
    const span = eventSpan(e.startDate, e.endDate);
    if (!span) return ['9999-99-99', 0];
    // 次の開催日(今日がお休みなら、その次に開いている日)。
    const next = nextOpenDay(e, anchor) ?? (span.start < anchor ? anchor : span.start);
    return [next, daysBetween(span.start, span.end)];
  };
  return (a, b) => {
    const [da, la] = key(a);
    const [db, lb] = key(b);
    return da.localeCompare(db) || la - lb || compareByStartDate(a, b);
  };
}

export function compareByNewest(a: EventRecord, b: EventRecord): number {
  return b.createdAt.localeCompare(a.createdAt) || a.eventId.localeCompare(b.eventId);
}
