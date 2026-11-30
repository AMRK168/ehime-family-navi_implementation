// 日付ユーティリティ。日付の基準は日本時間(JST)。

const JST_OFFSET_MS = 9 * 60 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;
const DATE_RE = /^(\d{4})-(\d{2})-(\d{2})$/;
const DATETIME_RE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})?$/;
const HAS_TZ_RE = /(Z|[+-]\d{2}:\d{2})$/;

/** YYYY-MM-DD 形式で、暦に実在する日付か。 */
export function isRealDate(value: string): boolean {
  const m = DATE_RE.exec(value);
  if (!m) return false;
  const y = Number(m[1]);
  const mo = Number(m[2]);
  const d = Number(m[3]);
  const dt = new Date(Date.UTC(y, mo - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === mo - 1 && dt.getUTCDate() === d;
}

/** YYYY-MM-DD または ISO 8601 日時として妥当か。 */
export function isIsoDateOrDateTime(value: string): boolean {
  if (isRealDate(value)) return true;
  return DATETIME_RE.test(value) && isRealDate(value.slice(0, 10)) && !Number.isNaN(Date.parse(value));
}

/** 日付または日時を JST の YYYY-MM-DD にする。タイムゾーン無しの日時は JST とみなす。不正なら null。 */
export function jstDateOf(value: string | null | undefined): string | null {
  if (!value) return null;
  if (isRealDate(value)) return value;
  if (!isIsoDateOrDateTime(value)) return null;
  if (!HAS_TZ_RE.test(value)) return value.slice(0, 10);
  return new Date(Date.parse(value) + JST_OFFSET_MS).toISOString().slice(0, 10);
}

export function todayJst(now: Date = new Date()): string {
  return new Date(now.getTime() + JST_OFFSET_MS).toISOString().slice(0, 10);
}

/** b - a を日数で返す(YYYY-MM-DD 同士)。 */
export function daysBetween(a: string, b: string): number {
  return Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / DAY_MS);
}

export function addDays(date: string, days: number): string {
  return new Date(Date.parse(`${date}T00:00:00Z`) + days * DAY_MS).toISOString().slice(0, 10);
}

/** イベントの開催期間(JST日付)。開始日が無ければ null。終了日が無ければ開始日と同じ。 */
export function eventSpan(startDate: string | null, endDate: string | null): { start: string; end: string } | null {
  const start = jstDateOf(startDate);
  if (!start) return null;
  const end = jstDateOf(endDate) ?? start;
  return { start, end: end < start ? start : end };
}
