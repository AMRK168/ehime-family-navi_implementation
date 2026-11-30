import { isIsoDateOrDateTime, jstDateOf } from './dates.js';
import { badRequest } from './http.js';
import { IMAGE_KEY_RE } from './images.js';
import type { EventDraft } from './types.js';
import { optString, reqString, type JsonObject } from './validation.js';

// 掲載申請(submissions)と掲載編集(my-listings)で共通の入力検証。

const TITLE_MAX = 100;
const LOCATION_MAX = 100;
const DESCRIPTION_MAX = 2000;

export const EDITABLE_FIELDS = ['title', 'startDate', 'endDate', 'locationName', 'description'] as const;
export type EditableField = (typeof EDITABLE_FIELDS)[number];
export type EventEdit = Partial<Record<EditableField, string>>;

function dateField(o: JsonObject, key: 'startDate' | 'endDate'): string | undefined {
  const v = optString(o, key, 40);
  if (v !== undefined && !isIsoDateOrDateTime(v)) throw badRequest(`${key} は YYYY-MM-DD または ISO 8601 日時で指定してください`);
  return v;
}

export function assertDateOrder(startDate: string | null, endDate: string | null): void {
  const s = jstDateOf(startDate);
  const e = jstDateOf(endDate);
  if (s && e && e < s) throw badRequest('endDate は startDate 以降で指定してください');
}

/** 掲載申請の eventDraft。title/startDate/locationName/description が必須、endDate 省略時は startDate と同じ。 */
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
  };
}

/** 掲載編集。編集可能項目以外は無視する。指定された項目は空にできない。 */
export function parseEdit(o: JsonObject): EventEdit {
  const edit: EventEdit = {};
  if (o.title !== undefined) edit.title = reqString(o, 'title', TITLE_MAX);
  if (o.locationName !== undefined) edit.locationName = reqString(o, 'locationName', LOCATION_MAX);
  if (o.description !== undefined) edit.description = reqString(o, 'description', DESCRIPTION_MAX);
  if (o.startDate !== undefined) edit.startDate = reqString(o, 'startDate', 40);
  if (o.endDate !== undefined) edit.endDate = reqString(o, 'endDate', 40);
  for (const key of ['startDate', 'endDate'] as const) {
    const v = edit[key];
    if (v !== undefined && !isIsoDateOrDateTime(v)) throw badRequest(`${key} は YYYY-MM-DD または ISO 8601 日時で指定してください`);
  }
  if (Object.keys(edit).length === 0) throw badRequest('編集する項目がありません');
  return edit;
}
