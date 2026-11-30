import type { AuthedCtx } from '../context.js';
import { assertDateOrder, parseEdit } from '../eventFields.js';
import { toEventView } from '../eventView.js';
import { forbidden, notFound, ok, type ApiResponse } from '../http.js';
import { jstDateOf } from '../dates.js';
import { normalizeListerCode } from '../ids.js';
import { LISTER_CODE_HEADER } from '../constants.js';
import type { ListerCode } from '../types.js';
import { asObject } from '../validation.js';

/** X-Lister-Code を検証する。無い・存在しない・失効は 403。 */
async function requireLister(c: AuthedCtx): Promise<ListerCode> {
  const raw = c.req.headers[LISTER_CODE_HEADER];
  if (!raw) throw forbidden('掲載者コードが必要です');
  const found = await c.deps.tables.listerCodes.get(normalizeListerCode(raw));
  if (!found || found.revoked) throw forbidden('掲載者コードが無効です');
  return found;
}

export async function list(c: AuthedCtx): Promise<ApiResponse> {
  const lister = await requireLister(c);
  const events = [];
  for (const id of lister.ownerEventIds) {
    const e = await c.deps.tables.events.get(id);
    if (e) events.push(e);
  }
  events.sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  return ok(events.map((e) => toEventView(e, c, true)));
}

/** 編集できるのは title / startDate / endDate / locationName / description のみ。 */
export async function update(c: AuthedCtx): Promise<ApiResponse> {
  const lister = await requireLister(c);
  const eventId = c.params.eventId as string;
  if (!lister.ownerEventIds.includes(eventId)) throw forbidden('このイベントは編集できません');

  const event = await c.deps.tables.events.get(eventId);
  if (!event) throw notFound('イベントが見つかりませんでした');

  const edit = parseEdit(asObject(c.body));
  const next = { ...event, ...edit, updatedAt: new Date().toISOString() };
  assertDateOrder(next.startDate, next.endDate);
  if (edit.startDate !== undefined || edit.endDate !== undefined) {
    next.displayDeadline = jstDateOf(next.endDate) ?? jstDateOf(next.startDate);
  }
  await c.deps.tables.events.put(next);
  return ok(toEventView(next, c, true));
}
