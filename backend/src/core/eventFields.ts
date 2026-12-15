import { isRealDate } from './dates.js';
import { badRequest } from './http.js';
import { IMAGE_KEY_RE } from './images.js';
import { SUBMITTABLE_PRICE_BANDS } from './price.js';
import { HOURS_NOTE_MAX, parseClosedDates, parseHours, UNKNOWN_HOURS, type Hours } from './schedule.js';
import type { EventDraft, EventRecord, ListingChanges } from './types.js';
import { isObject, optString, reqOneOf, reqString, type JsonObject } from './validation.js';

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

  return {
    title: reqString(o, 'title', TITLE_MAX),
    startDate,
    endDate,
    locationName: reqString(o, 'locationName', LOCATION_MAX),
    description: reqString(o, 'description', DESCRIPTION_MAX),
    imageKey: imageKey ?? null,
    priceBand: reqOneOf(o.priceBand, SUBMITTABLE_PRICE_BANDS, 'priceBand'),
    hours: o.hours === undefined ? UNKNOWN_HOURS : parseHours(o.hours),
    closedDates: o.closedDates === undefined ? [] : parseClosedDates(o.closedDates, startDate, endDate),
    hoursNote: hoursNoteField(o),
  };
}

export interface SchedulePatch {
  startDate: string;
  endDate: string;
  hours: Hours;
  closedDates: string[];
}

/**
 * 掲載者がすぐ反映できる日程の変更(5章): 開催期間を縮める・開催時間を変える・お休みの日を足す/外す。
 * 期間を延ばす・開催日を移すのは変更の申請(運営の承認)にする。指定しない項目は今の値のまま。
 */
export function parseSchedulePatch(o: JsonObject, current: EventRecord): SchedulePatch {
  if (Object.keys(o).every((k) => !['startDate', 'endDate', 'hours', 'closedDates'].includes(k))) {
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
  return { startDate, endDate, hours, closedDates };
}

const CHANGE_KEYS = ['title', 'locationName', 'description', 'priceBand', 'hoursNote', 'startDate', 'endDate'] as const;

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
  const startDate = dateField(v, 'startDate');
  const endDate = dateField(v, 'endDate');
  if (startDate !== undefined) c.startDate = startDate;
  if (endDate !== undefined) c.endDate = endDate;
  if (startDate !== undefined && endDate !== undefined) assertDateOrder(startDate, endDate);
  if (Object.keys(c).length === 0) throw badRequest('変更する項目を1つ以上指定してください');
  return c;
}
