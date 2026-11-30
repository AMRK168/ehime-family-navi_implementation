import type { AuthedCtx } from '../context.js';
import { isPublished } from '../eventView.js';
import { badRequest, notFound, ok, type ApiResponse } from '../http.js';
import { newId } from '../ids.js';
import { asObject, optString, reqString } from '../validation.js';

// 来訪記録は本人専用。他ユーザーへ公開するAPIは作らない(SNS/口コミ化の回避)。

const VIA_RE = /^[a-z_]{1,30}$/;

/** 同じユーザー×イベントは重複登録せず、既存の記録を 200 で返す。 */
export async function create(c: AuthedCtx): Promise<ApiResponse> {
  const body = asObject(c.body);
  const eventId = reqString(body, 'eventId', 100);
  const via = optString(body, 'via', 30);
  if (via !== undefined && !VIA_RE.test(via)) throw badRequest('via は英小文字とアンダースコアで指定してください');

  const event = await c.deps.tables.events.get(eventId);
  if (!event || !isPublished(event)) throw notFound('イベントが見つかりませんでした');

  const existing = (await c.deps.tables.visits.query(c.userId)).find((v) => v.eventId === eventId);
  if (existing) return ok({ visitId: existing.visitId, eventId });

  const visitId = newId('vst');
  await c.deps.tables.visits.put({
    userId: c.userId,
    visitId,
    eventId,
    via: via ?? null,
    visitedAt: new Date().toISOString(),
  });
  return ok({ visitId, eventId }, 201);
}

export async function list(c: AuthedCtx): Promise<ApiResponse> {
  const mine = (await c.deps.tables.visits.query(c.userId)).sort((a, b) => b.visitedAt.localeCompare(a.visitedAt));
  return ok(mine.map((v) => ({ visitId: v.visitId, eventId: v.eventId, visitedAt: v.visitedAt })));
}

export async function remove(c: AuthedCtx): Promise<ApiResponse> {
  const visitId = c.params.visitId as string;
  const found = await c.deps.tables.visits.get(c.userId, visitId);
  if (!found) throw notFound('来訪記録が見つかりませんでした');
  await c.deps.tables.visits.delete(c.userId, visitId);
  return ok({ visitId, status: 'removed' });
}
