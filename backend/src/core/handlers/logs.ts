import { findBusinessOf } from '../businessAuth.js';
import { LOG_EVENT_TYPES, MAX_LOGS_PER_REQUEST } from '../constants.js';
import type { AuthedCtx } from '../context.js';
import { isIsoDateOrDateTime } from '../dates.js';
import { badRequest, ok, type ApiResponse } from '../http.js';
import { newId } from '../ids.js';
import { sanitizePayload } from '../sanitize.js';
import type { LogItem } from '../types.js';
import { asObject, isObject, reqOneOf } from '../validation.js';

/** 1リクエスト最大50件。1件でも不正なら全体を400にし、何も保存しない。 */
export async function post(c: AuthedCtx): Promise<ApiResponse> {
  const events = asObject(c.body).events;
  if (!Array.isArray(events) || events.length === 0 || events.length > MAX_LOGS_PER_REQUEST) {
    throw badRequest(`events は1〜${MAX_LOGS_PER_REQUEST}件の配列で指定してください`);
  }
  const createdAt = new Date().toISOString();
  // 事業者のメンバーの操作は実証実験の集計から外せるよう印を付ける(business_listing_spec_v2.md 4.6)。
  const isBusiness = (await findBusinessOf(c.deps.tables, c.userId)) !== null;
  const items: LogItem[] = events.map((raw, i) => {
    const o = asObject(raw, `events[${i}]`);
    if (o.payload !== undefined && !isObject(o.payload)) throw badRequest(`events[${i}].payload はオブジェクトで指定してください`);
    if (o.clientTime !== undefined && (typeof o.clientTime !== 'string' || !isIsoDateOrDateTime(o.clientTime))) {
      throw badRequest(`events[${i}].clientTime は ISO 8601 日時で指定してください`);
    }
    return {
      logId: newId('log'),
      userId: c.userId,
      eventType: reqOneOf(o.eventType, LOG_EVENT_TYPES, `events[${i}].eventType`),
      payload: sanitizePayload(isObject(o.payload) ? o.payload : {}),
      clientTime: typeof o.clientTime === 'string' ? o.clientTime : null,
      createdAt,
      ...(isBusiness ? { isBusiness: true } : {}),
    };
  });
  await Promise.all(items.map((item) => c.deps.tables.logs.put(item)));
  return ok({ accepted: items.length }, 202);
}
