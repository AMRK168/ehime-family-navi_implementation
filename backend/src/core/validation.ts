import { badRequest } from './http.js';

export type JsonObject = Record<string, unknown>;

export function isObject(v: unknown): v is JsonObject {
  return typeof v === 'object' && v !== null && !Array.isArray(v);
}

export function asObject(v: unknown, label = 'リクエストボディ'): JsonObject {
  if (!isObject(v)) throw badRequest(`${label}はJSONオブジェクトで指定してください`);
  return v;
}

/** 空でない文字列(前後の空白は除去)。 */
export function reqString(o: JsonObject, key: string, max: number): string {
  const v = o[key];
  if (typeof v !== 'string' || v.trim() === '') throw badRequest(`${key} は必須です`);
  const t = v.trim();
  if (t.length > max) throw badRequest(`${key} は${max}文字以内で指定してください`);
  return t;
}

export function optString(o: JsonObject, key: string, max: number): string | undefined {
  const v = o[key];
  if (v === undefined || v === null) return undefined;
  if (typeof v !== 'string') throw badRequest(`${key} は文字列で指定してください`);
  const t = v.trim();
  if (t.length > max) throw badRequest(`${key} は${max}文字以内で指定してください`);
  return t === '' ? undefined : t;
}

export function reqBoolean(o: JsonObject, key: string): boolean {
  const v = o[key];
  if (typeof v !== 'boolean') throw badRequest(`${key} は true/false で必須です`);
  return v;
}

export function reqOneOf<T extends string>(value: unknown, allowed: readonly T[], label: string): T {
  if (typeof value !== 'string' || !(allowed as readonly string[]).includes(value)) {
    throw badRequest(`${label} は ${allowed.join(' / ')} のいずれかで指定してください`);
  }
  return value as T;
}

/** 許可されたキー以外を含むボディを拒否する(自由記述の混入防止)。 */
export function rejectUnknownKeys(o: JsonObject, allowed: readonly string[]): void {
  const extra = Object.keys(o).filter((k) => !allowed.includes(k));
  if (extra.length > 0) throw badRequest(`指定できない項目があります: ${extra.join(', ')}`);
}

export function reqInt(v: unknown, label: string, min: number, max: number): number {
  if (typeof v !== 'number' || !Number.isInteger(v) || v < min || v > max) {
    throw badRequest(`${label} は${min}〜${max}の整数で指定してください`);
  }
  return v;
}
