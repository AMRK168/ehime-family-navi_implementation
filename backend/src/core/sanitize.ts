import { isObject, type JsonObject } from './validation.js';

// 個人を特定しうる値の混入を防ぐため、キー名を単語に分解して判定する。
// 例: contactPhone -> [contact, phone], locationName -> [location, name]
const BANNED_WORDS = new Set([
  'phone', 'tel', 'telephone', 'mobile', 'contact', 'email', 'mail',
  'name', 'address', 'lat', 'lng', 'lon', 'latitude', 'longitude',
]);

const MAX_DEPTH = 4;
const MAX_STRING = 200;
const MAX_ARRAY = 50;

function wordsOf(key: string): string[] {
  return key
    .replace(/([a-z0-9])([A-Z])/g, '$1 $2')
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter(Boolean);
}

export function isBannedKey(key: string): boolean {
  return wordsOf(key).some((w) => BANNED_WORDS.has(w));
}

function cleanValue(v: unknown, depth: number): unknown {
  if (typeof v === 'string') return v.slice(0, MAX_STRING);
  if (typeof v === 'number' || typeof v === 'boolean' || v === null) return v;
  if (depth >= MAX_DEPTH) return undefined;
  if (Array.isArray(v)) return v.slice(0, MAX_ARRAY).map((x) => cleanValue(x, depth + 1)).filter((x) => x !== undefined);
  if (isObject(v)) return sanitizePayload(v, depth + 1);
  return undefined;
}

/** ログ payload から禁止キーを再帰的に除去し、サイズを制限する。 */
export function sanitizePayload(payload: JsonObject, depth = 0): JsonObject {
  const out: JsonObject = {};
  for (const [key, value] of Object.entries(payload)) {
    if (isBannedKey(key)) continue;
    const cleaned = cleanValue(value, depth);
    if (cleaned !== undefined) out[key] = cleaned;
  }
  return out;
}
