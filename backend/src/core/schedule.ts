// 開催日程(開催期間・開催時間・お休み)。specs/business_listing_spec_v2.md 3章。
// 開催日の判定はここだけで行い、予約・一覧・検索・おすすめ・共有ページで共有する。
import { addDays, eventSpan, isRealDate } from './dates.js';
import { badRequest } from './http.js';
import { isObject } from './validation.js';

export const WEEKDAYS = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat'] as const;
export type Weekday = (typeof WEEKDAYS)[number];
const WEEKDAY_LABELS: Record<Weekday, string> = { sun: '日', mon: '月', tue: '火', wed: '水', thu: '木', fri: '金', sat: '土' };

export interface TimeSlot {
  open: string;
  close: string;
}

export type Hours =
  | { mode: 'unknown' }
  | { mode: 'daily'; slots: TimeSlot[] }
  | { mode: 'weekly'; days: Record<Weekday, TimeSlot[]> };

/** 1日の時間帯の上限(昼休みのある催し用に2つまで)。 */
export const MAX_SLOTS_PER_DAY = 2;
export const MAX_CLOSED_DATES = 100;
export const HOURS_NOTE_MAX = 60;
export const UNKNOWN_HOURS: Hours = { mode: 'unknown' };

/** 日程を持つもの(EventRecord・EventDraft の共通部分)。 */
export interface Scheduled {
  startDate: string | null;
  endDate: string | null;
  hours?: Hours;
  closedDates?: string[];
  /** 開催日の一覧(recurrence.ts で展開。昇順)。無ければ期間内の毎日(時間・お休みで判定)。 */
  openDates?: string[];
}

const TIME_RE = /^([01]\d|2[0-3]):([0-5]\d)$/;

function parseSlots(v: unknown, label: string): TimeSlot[] {
  if (!Array.isArray(v) || v.length > MAX_SLOTS_PER_DAY) throw badRequest(`${label} は${MAX_SLOTS_PER_DAY}件までの配列で指定してください`);
  const slots = v.map((s, i) => {
    if (!isObject(s) || typeof s.open !== 'string' || typeof s.close !== 'string' || !TIME_RE.test(s.open) || !TIME_RE.test(s.close)) {
      throw badRequest(`${label}[${i}] は { open: "HH:MM", close: "HH:MM" } で指定してください`);
    }
    if (s.open >= s.close) throw badRequest(`${label}[${i}] の終了時刻は開始時刻より後にしてください`);
    return { open: s.open, close: s.close };
  });
  slots.sort((a, b) => a.open.localeCompare(b.open));
  for (let i = 1; i < slots.length; i++) {
    if ((slots[i] as TimeSlot).open < (slots[i - 1] as TimeSlot).close) throw badRequest(`${label} の時間帯が重なっています`);
  }
  return slots;
}

/** hours の入力検証。daily は1件以上、weekly は7曜日すべてを指定し、1曜日以上に時間帯があること。 */
export function parseHours(v: unknown): Hours {
  if (!isObject(v)) throw badRequest('hours はオブジェクトで指定してください');
  if (v.mode === 'unknown') return { mode: 'unknown' };
  if (v.mode === 'daily') {
    const slots = parseSlots(v.slots, 'hours.slots');
    if (slots.length === 0) throw badRequest('hours.slots を1件以上指定してください');
    return { mode: 'daily', slots };
  }
  if (v.mode === 'weekly') {
    if (!isObject(v.days)) throw badRequest('hours.days は曜日ごとのオブジェクトで指定してください');
    const raw = v.days;
    const days = Object.fromEntries(WEEKDAYS.map((d) => [d, parseSlots(raw[d], `hours.days.${d}`)])) as Record<Weekday, TimeSlot[]>;
    if (WEEKDAYS.every((d) => days[d].length === 0)) throw badRequest('開催する曜日を1つ以上指定してください');
    return { mode: 'weekly', days };
  }
  throw badRequest('hours.mode は unknown / daily / weekly のいずれかで指定してください');
}

/** closedDates の入力検証。重複は除き、昇順にする。開催期間の外の日付は拒否する。 */
export function parseClosedDates(v: unknown, startDate: string, endDate: string): string[] {
  if (!Array.isArray(v) || v.length > MAX_CLOSED_DATES) throw badRequest(`closedDates は${MAX_CLOSED_DATES}件までの配列で指定してください`);
  const set = new Set<string>();
  for (const d of v) {
    if (typeof d !== 'string' || !isRealDate(d)) throw badRequest('closedDates は YYYY-MM-DD の配列で指定してください');
    if (d < startDate || d > endDate) throw badRequest(`お休みの日 ${d} が開催期間の外です`);
    set.add(d);
  }
  return [...set].sort();
}

function weekdayOf(date: string): Weekday {
  return WEEKDAYS[new Date(`${date}T00:00:00Z`).getUTCDay()] as Weekday;
}

/** その日の時間帯。時間未定(unknown)は空配列ではなく null。 */
export function slotsOn(hours: Hours | undefined, date: string): TimeSlot[] | null {
  if (!hours || hours.mode === 'unknown') return null;
  if (hours.mode === 'daily') return hours.slots;
  return hours.days[weekdayOf(date)];
}

/** 開催日か: 期間内、(曜日ごとなら)その曜日に時間帯がある、お休みの日でない。 */
export function isOpenDay(e: Scheduled, date: string): boolean {
  const span = eventSpan(e.startDate, e.endDate);
  if (!span || date < span.start || date > span.end) return false;
  if (e.closedDates?.includes(date)) return false;
  // 開催日の決め方(recurrence.ts)を持つ掲載は、展開済みの一覧だけを見る。
  if (e.openDates) return e.openDates.includes(date);
  const slots = slotsOn(e.hours, date);
  return slots === null || slots.length > 0;
}

/** from 以降(from を含む)で最初の開催日。until(既定は終了日)までに無ければ null。 */
export function nextOpenDay(e: Scheduled, from: string, until?: string): string | null {
  const span = eventSpan(e.startDate, e.endDate);
  if (!span) return null;
  const last = until && until < span.end ? until : span.end;
  if (e.openDates) {
    const start = from > span.start ? from : span.start;
    return e.openDates.find((d) => d >= start && d <= last && !e.closedDates?.includes(d)) ?? null;
  }
  // 曜日のくり返しは7日で一巡するので、お休みの日の数 + 7日 を調べれば足りる(長い期間でも全日は回さない)。
  const limit = (e.closedDates?.length ?? 0) + 8;
  let d = from > span.start ? from : span.start;
  for (let i = 0; d <= last && i < limit; i++, d = addDays(d, 1)) {
    if (isOpenDay(e, d)) return d;
  }
  return null;
}

/** [from, to] に開催日が1日以上あるか。 */
export function hasOpenDayIn(e: Scheduled, from: string, to: string): boolean {
  return nextOpenDay(e, from, to) !== null;
}

// ---------- 文字列化(運営への通知メール・共有ページ用。アプリ側の表示は app の format で行う) ----------

function slotsLabel(slots: TimeSlot[]): string {
  return slots.map((s) => `${s.open}〜${s.close}`).join('、');
}

export function hoursLabel(hours: Hours | undefined): string {
  if (!hours || hours.mode === 'unknown') return '時間未定';
  if (hours.mode === 'daily') return slotsLabel(hours.slots);
  const order: Weekday[] = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  return order.map((d) => `${WEEKDAY_LABELS[d]} ${hours.days[d].length > 0 ? slotsLabel(hours.days[d]) : '休み'}`).join(' / ');
}

export function closedLabel(e: Scheduled): string {
  const parts: string[] = [];
  if (e.hours?.mode === 'weekly') {
    const weekly = e.hours.days;
    const closed = (['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'] as Weekday[]).filter((d) => weekly[d].length === 0);
    if (closed.length > 0) parts.push(`毎週${closed.map((d) => WEEKDAY_LABELS[d]).join('・')}曜`);
  }
  if (e.closedDates && e.closedDates.length > 0) parts.push(e.closedDates.join('、'));
  return parts.length > 0 ? parts.join('、') : 'なし';
}
