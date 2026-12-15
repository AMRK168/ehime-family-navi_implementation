// 開催日の決め方(期間中は毎日 / 毎週 / 隔週 / 毎月 第n曜日 / 日付を選ぶ)。2026-12-15 の決定(business_listing_spec_v2.md 3.5)。
// 決まりは保存時に「実際の開催日の一覧」(openDates)に展開する。予約・検索・おすすめ・表示はその一覧だけを見る。
import { addDays, daysBetween, isRealDate } from './dates.js';
import { badRequest } from './http.js';
import { WEEKDAYS, type Hours, type Weekday } from './schedule.js';
import { isObject } from './validation.js';

export type Recurrence =
  | { type: 'daily' }
  | { type: 'weekly'; weekdays: Weekday[] }
  /** 開始日の週(月曜はじまり)から2週ごと。 */
  | { type: 'biweekly'; weekdays: Weekday[] }
  /** 毎月の第n(1〜5)の曜日。 */
  | { type: 'monthly'; weeks: number[]; weekdays: Weekday[] }
  | { type: 'dates'; dates: string[] };

export const DAILY: Recurrence = { type: 'daily' };
/** 開催日の一覧の上限(掲載は最長3か月なので、毎日でも足りる)。 */
export const MAX_OPEN_DATES = 120;
const WEEKDAY_LABELS: Record<Weekday, string> = { sun: '日', mon: '月', tue: '火', wed: '水', thu: '木', fri: '金', sat: '土' };
const LABEL_ORDER: Weekday[] = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

function parseWeekdays(v: unknown): Weekday[] {
  if (!Array.isArray(v) || v.length === 0 || v.some((d) => !(WEEKDAYS as readonly unknown[]).includes(d))) {
    throw badRequest('recurrence.weekdays は sun〜sat の配列(1つ以上)で指定してください');
  }
  return [...new Set(v as Weekday[])].sort((a, b) => WEEKDAYS.indexOf(a) - WEEKDAYS.indexOf(b));
}

/** recurrence の入力検証。dates は開催期間の中の日付だけ。 */
export function parseRecurrence(v: unknown, startDate: string, endDate: string): Recurrence {
  if (!isObject(v)) throw badRequest('recurrence はオブジェクトで指定してください');
  switch (v.type) {
    case 'daily':
      return DAILY;
    case 'weekly':
    case 'biweekly':
      return { type: v.type, weekdays: parseWeekdays(v.weekdays) };
    case 'monthly': {
      const weeks = v.weeks;
      if (!Array.isArray(weeks) || weeks.length === 0 || weeks.some((w) => !Number.isInteger(w) || (w as number) < 1 || (w as number) > 5)) {
        throw badRequest('recurrence.weeks は 1〜5 の配列(1つ以上)で指定してください');
      }
      return { type: 'monthly', weeks: [...new Set(weeks as number[])].sort(), weekdays: parseWeekdays(v.weekdays) };
    }
    case 'dates': {
      const dates = v.dates;
      if (!Array.isArray(dates) || dates.length === 0 || dates.length > MAX_OPEN_DATES) {
        throw badRequest(`recurrence.dates は${MAX_OPEN_DATES}件までの日付の配列(1つ以上)で指定してください`);
      }
      for (const d of dates) {
        if (typeof d !== 'string' || !isRealDate(d)) throw badRequest('recurrence.dates は YYYY-MM-DD の配列で指定してください');
        if (d < startDate || d > endDate) throw badRequest(`開催日 ${d} が開催期間の外です`);
      }
      return { type: 'dates', dates: [...new Set(dates as string[])].sort() };
    }
    default:
      throw badRequest('recurrence.type は daily / weekly / biweekly / monthly / dates のいずれかで指定してください');
  }
}

function weekdayOf(date: string): Weekday {
  return WEEKDAYS[new Date(`${date}T00:00:00Z`).getUTCDay()] as Weekday;
}

/** その週の月曜日。 */
function mondayOf(date: string): string {
  const dow = new Date(`${date}T00:00:00Z`).getUTCDay();
  return addDays(date, -((dow + 6) % 7));
}

/** 決まりに合う日か(期間・時間・お休みは見ない)。 */
export function matchesRecurrence(r: Recurrence, date: string, startDate: string): boolean {
  switch (r.type) {
    case 'daily':
      return true;
    case 'weekly':
      return r.weekdays.includes(weekdayOf(date));
    case 'biweekly':
      return r.weekdays.includes(weekdayOf(date)) && Math.floor(daysBetween(mondayOf(startDate), date) / 7) % 2 === 0;
    case 'monthly':
      return r.weekdays.includes(weekdayOf(date)) && r.weeks.includes(Math.ceil(Number(date.slice(8, 10)) / 7));
    case 'dates':
      return r.dates.includes(date);
  }
}

export interface ExpandInput {
  startDate: string;
  endDate: string;
  recurrence: Recurrence;
  hours: Hours;
  closedDates: string[];
}

/** 実際の開催日の一覧: 期間内で、決まりに合い、(曜日ごとの時間なら)その曜日に時間があり、お休みでない日。 */
export function expandOpenDates(x: ExpandInput): string[] {
  const out: string[] = [];
  const closed = new Set(x.closedDates);
  for (let d = x.startDate; d <= x.endDate && out.length < MAX_OPEN_DATES; d = addDays(d, 1)) {
    if (closed.has(d) || !matchesRecurrence(x.recurrence, d, x.startDate)) continue;
    if (x.hours.mode === 'weekly' && x.hours.days[weekdayOf(d)].length === 0) continue;
    out.push(d);
  }
  return out;
}

/** 展開して、開催日が1日も無ければ 400。 */
export function requireOpenDates(x: ExpandInput): string[] {
  const dates = expandOpenDates(x);
  if (dates.length === 0) throw badRequest('開催期間・開催日の決め方・時間・お休みの組み合わせで、開催日が1日もありません');
  return dates;
}

function weekdaysLabel(ws: Weekday[]): string {
  return LABEL_ORDER.filter((w) => ws.includes(w)).map((w) => WEEKDAY_LABELS[w]).join('・');
}

/** 「隔週土曜」「毎週土・日曜」「毎月第2・第4土曜」「期間中毎日」「指定日(3日)」 */
export function recurrenceLabel(r: Recurrence | undefined): string {
  if (!r || r.type === 'daily') return '期間中毎日';
  if (r.type === 'weekly') return `毎週${weekdaysLabel(r.weekdays)}曜`;
  if (r.type === 'biweekly') return `隔週${weekdaysLabel(r.weekdays)}曜`;
  if (r.type === 'monthly') return `毎月${r.weeks.map((w) => `第${w}`).join('・')}${weekdaysLabel(r.weekdays)}曜`;
  return `指定日(${r.dates.length}日)`;
}
