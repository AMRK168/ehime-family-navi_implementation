import { badRequest } from './http.js';

export const DEFAULT_LIMIT = 20;
export const MAX_LIMIT = 50;

/** limit は1以上の整数。MAX_LIMIT を超える値は MAX_LIMIT に丸める。 */
export function parseLimit(raw: string | undefined, fallback = DEFAULT_LIMIT): number {
  if (raw === undefined || raw === '') return fallback;
  if (!/^\d+$/.test(raw) || Number(raw) < 1) throw badRequest('limit は1以上の整数で指定してください');
  return Math.min(Number(raw), MAX_LIMIT);
}

export function encodeCursor(offset: number): string {
  return Buffer.from(String(offset), 'utf8').toString('base64url');
}

export function decodeCursor(cursor: string | undefined): number {
  if (cursor === undefined || cursor === '') return 0;
  const text = Buffer.from(cursor, 'base64url').toString('utf8');
  if (!/^\d+$/.test(text)) throw badRequest('cursor が不正です');
  return Number(text);
}

export interface Page<T> {
  items: T[];
  nextCursor: string | null;
  hasMore: boolean;
}

export function paginate<T>(all: T[], query: Record<string, string>): Page<T> {
  const limit = parseLimit(query.limit);
  const offset = decodeCursor(query.cursor);
  const items = all.slice(offset, offset + limit);
  const hasMore = offset + limit < all.length;
  return { items, nextCursor: hasMore ? encodeCursor(offset + limit) : null, hasMore };
}
