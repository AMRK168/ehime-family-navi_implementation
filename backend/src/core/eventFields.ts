import { isRealDate } from './dates.js';
import { badRequest } from './http.js';
import { IMAGE_KEY_RE } from './images.js';
import { SUBMITTABLE_PRICE_BANDS } from './price.js';
import { HOURS_NOTE_MAX, parseClosedDates, parseHours, UNKNOWN_HOURS, type Hours } from './schedule.js';
import { DAILY, expandOpenDates, parseRecurrence, requireOpenDates, type Recurrence } from './recurrence.js';
import type { EventDraft, EventRecord, ListingChanges } from './types.js';
import { isObject, optString, reqBoolean, reqOneOf, reqString, type JsonObject } from './validation.js';

// 掲載申請(submissions)・掲載者による日程の変更(my-listings)・変更の申請(requests)で共通の入力検証。
// 日付はすべて JST の YYYY-MM-DD(business_listing_spec_v2.md 3章。時刻は hours で持つ)。

const TITLE_MAX = 100;
const LOCATION_MAX = 100;
const DESCRIPTION_MAX = 2000;

function dateField(o: JsonObject, key: 'startDate' | 'endDate'): string | undefined {
  const v = optString(o, key, 10);
  if (v !== undefined && !isRealDate(v)) throw badRequest(`${key} は YYYY-MM-DD で指定してください`);
  return v;
}

export function assertDateOrder(startDate: string, endDate: string): void {
  if (endDate < startDate) throw badRequest('endDate は startDate 以降で指定してください');
}

const WEBSITE_MAX = 500;

/** ホームページの URL(任意)。空なら null。http/https だけ。 */
function websiteField(o: JsonObject): string | null {
  const v = optString(o, 'websiteUrl', WEBSITE_MAX);
  if (v === undefined) return null;
  try {
    const u = new URL(v);
    if ((u.protocol !== 'https:' && u.protocol !== 'http:') || u.username || u.password) throw new Error('scheme');
  } catch {
    throw badRequest('websiteUrl は http:// か https:// で始まるホームページの URL で指定してください');
  }
  return v;
}

function hoursNoteField(o: JsonObject): string | null {
  return optString(o, 'hoursNote', HOURS_NOTE_MAX) ?? null;
}

/**
 * 掲載申請の eventDraft。title/startDate/locationName/description/priceBand が必須、endDate 省略時は startDate と同じ。
 * hours 省略時は時間未定、closedDates 省略時はなし。
 */
export function parseDraft(o: JsonObject): EventDraft {
  const startDate = dateField(o, 'startDate');
  if (startDate === undefined) throw badRequest('startDate は必須です');
  const endDate = dateField(o, 'endDate') ?? startDate;
  assertDateOrder(startDate, endDate);

  const imageKey = optString(o, 'imageKey', 200);
  if (imageKey !== undefined && !IMAGE_KEY_RE.test(imageKey)) throw badRequest('imageKey が不正です');

  const hours = o.hours === undefined ? UNKNOWN_HOURS : parseHours(o.hours);
  const closedDates = o.closedDates === undefined ? [] : parseClosedDates(o.closedDates, startDate, endDate);
  const recurrence = o.recurrence === undefined ? DAILY : parseRecurrence(o.recurrence, startDate, endDate);
  return {
    title: reqString(o, 'title', TITLE_MAX),
    startDate,
    endDate,
    locationName: reqString(o, 'locationName', LOCATION_MAX),
    description: reqString(o, 'description', DESCRIPTION_MAX),
    imageKey: imageKey ?? null,
    priceBand: reqOneOf(o.priceBand, SUBMITTABLE_PRICE_BANDS, 'priceBand'),
    hours,
    closedDates,
    hoursNote: hoursNoteField(o),
    recurrence,
    openDates: requireOpenDates({ startDate, endDate, recurrence, hours, closedDates }),
    reservationRequired: reqBoolean(o, 'reservationRequired'),
    websiteUrl: websiteField(o),
  };
}

export interface SchedulePatch {
  startDate: string;
  endDate: string;
  hours: Hours;
  closedDates: string[];
  recurrence: Recurrence;
  openDates: string[];
}

export const SCHEDULE_KEYS = ['startDate', 'endDate', 'hours', 'closedDates', 'recurrence'] as const;

/**
 * 掲載者がすぐ反映できる日程の変更(5章): 開催期間を縮める・開催時間を変える・お休みの日を足す/外す。
 * 期間を延ばす・開催日を移すのは変更の申請(運営の承認)にする。指定しない項目は今の値のまま。
 */
export function parseSchedulePatch(o: JsonObject, current: EventRecord): SchedulePatch {
  if (Object.keys(o).every((k) => !(SCHEDULE_KEYS as readonly string[]).includes(k))) {
    throw badRequest('変更する項目がありません');
  }
  const curStart = current.startDate as string;
  const curEnd = current.endDate ?? curStart;
  const startDate = dateField(o, 'startDate') ?? curStart;
  const endDate = dateField(o, 'endDate') ?? curEnd;
  assertDateOrder(startDate, endDate);
  if (startDate < curStart || endDate > curEnd) {
    throw badRequest('開催期間を延ばす・別の日に移す変更は、「運営への連絡」から変更の申請をしてください');
  }
  const hours = o.hours === undefined ? current.hours ?? UNKNOWN_HOURS : parseHours(o.hours);
  // 期間を縮めたら、期間の外になったお休みの日は自動で外す。
  const closedDates = o.closedDates === undefined
    ? (current.closedDates ?? []).filter((d) => d >= startDate && d <= endDate)
    : parseClosedDates(o.closedDates, startDate, endDate);
  // 決まりを指定しなければ今のまま。「日付を選ぶ」は、縮めた期間の外の日付を外す。
  const recurrence = o.recurrence === undefined ? keepRecurrence(current.recurrence ?? DAILY, startDate, endDate) : parseRecurrence(o.recurrence, startDate, endDate);
  // 期間・決まり・時間だけで開催日が無いのは入力の誤り(400)。お休みの日で全部休みにするのは認める
  // (急な事情で残りを全部休む場合。開催日が無くなった掲載は一覧に出なくなる)。
  requireOpenDates({ startDate, endDate, recurrence, hours, closedDates: [] });
  const openDates = expandOpenDates({ startDate, endDate, recurrence, hours, closedDates });
  return { startDate, endDate, hours, closedDates, recurrence, openDates };
}

/** 期間を縮めたときの決まり。「日付を選ぶ」は期間の外の日付を外す(残らなければ 400)。 */
export function keepRecurrence(r: Recurrence, startDate: string, endDate: string): Recurrence {
  if (r.type !== 'dates') return r;
  const dates = r.dates.filter((d) => d >= startDate && d <= endDate);
  if (dates.length === 0) throw badRequest('選んだ開催日がすべて開催期間の外になります');
  return { type: 'dates', dates };
}

const CHANGE_KEYS = ['title', 'locationName', 'description', 'priceBand', 'hoursNote', 'reservationRequired', 'websiteUrl', 'startDate', 'endDate'] as const;

/** 変更の申請の内容。指定された項目だけ検証して返す。1項目以上が必要。 */
export function parseChanges(v: unknown): ListingChanges {
  if (!isObject(v)) throw badRequest('changes はオブジェクトで指定してください');
  const extra = Object.keys(v).filter((k) => !(CHANGE_KEYS as readonly string[]).includes(k));
  if (extra.length > 0) throw badRequest(`変更の申請で指定できない項目です: ${extra.join(', ')}`);
  const c: ListingChanges = {};
  if (v.title !== undefined) c.title = reqString(v, 'title', TITLE_MAX);
  if (v.locationName !== undefined) c.locationName = reqString(v, 'locationName', LOCATION_MAX);
  if (v.description !== undefined) c.description = reqString(v, 'description', DESCRIPTION_MAX);
  if (v.priceBand !== undefined) c.priceBand = reqOneOf(v.priceBand, SUBMITTABLE_PRICE_BANDS, 'priceBand');
  if (v.hoursNote !== undefined) c.hoursNote = hoursNoteField(v);
  if (v.reservationRequired !== undefined) c.reservationRequired = reqBoolean(v, 'reservationRequired');
  if (v.websiteUrl !== undefined) c.websiteUrl = websiteField(v);
  const startDate = dateField(v, 'startDate');
  const endDate = dateField(v, 'endDate');
  if (startDate !== undefined) c.startDate = startDate;
  if (endDate !== undefined) c.endDate = endDate;
  if (startDate !== undefined && endDate !== undefined) assertDateOrder(startDate, endDate);
  if (Object.keys(c).length === 0) throw badRequest('変更する項目を1つ以上指定してください');
  return c;
}
