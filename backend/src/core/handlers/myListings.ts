import { requireBusiness, requireOwnedEvent } from '../businessAuth.js';
import type { AuthedCtx } from '../context.js';
import { parseSchedulePatch, SCHEDULE_KEYS } from '../eventFields.js';
import { toEventView } from '../eventView.js';
import { conflict, ok, type ApiResponse } from '../http.js';
import { notifyOperator } from '../operatorMail.js';
import { postMessage, submissionOfEvent } from '../threads.js';
import { asObject } from '../validation.js';

// 掲載管理(business_listing_spec_v2.md 4・5章)。権限はゲスト ID で判定し、自分の事業者のイベントだけを扱う。

/** 自分の事業者のイベント(取り下げ・掲載期間切れも含む)。新しい順。 */
export async function list(c: AuthedCtx): Promise<ApiResponse> {
  const business = await requireBusiness(c);
  const mine = (await c.deps.tables.events.scan())
    .filter((e) => e.source === 'user_submitted' && e.ownerBusinessId === business.businessId)
    .sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  return ok(mine.map((e) => toEventView(e, c, true)));
}

/**
 * 日程の変更(すぐ反映): 開催期間を縮める・開催時間を変える・お休みの日を足す/外す。
 * それ以外の項目は受け付けない(料金・タイトルなどは変更の申請)。
 */
export async function updateSchedule(c: AuthedCtx): Promise<ApiResponse> {
  const business = await requireBusiness(c);
  const event = await requireOwnedEvent(c, business, c.params.eventId as string);
  if (event.submissionStatus === 'withdrawn') throw conflict('取り下げた掲載は変更できません');
  const body = asObject(c.body);
  const extra = Object.keys(body).filter((k) => !(SCHEDULE_KEYS as readonly string[]).includes(k));
  if (extra.length > 0) {
    throw conflict(`日程以外の項目(${extra.join(', ')})は変更できません。「運営への連絡」から変更の申請をしてください`);
  }
  const patch = parseSchedulePatch(body, event);
  const next = { ...event, ...patch, displayDeadline: patch.endDate, updatedAt: new Date().toISOString() };
  await c.deps.tables.events.put(next);
  return ok(toEventView(next, c, true));
}

/** 取り下げ(すぐ非公開。運営にも知らせる)。2回目以降はそのまま返す。 */
export async function withdraw(c: AuthedCtx): Promise<ApiResponse> {
  const business = await requireBusiness(c);
  const event = await requireOwnedEvent(c, business, c.params.eventId as string);
  if (event.submissionStatus === 'withdrawn') return ok(toEventView(event, c, true));
  const now = new Date().toISOString();
  const next = { ...event, submissionStatus: 'withdrawn' as const, withdrawnAt: now, updatedAt: now };
  await c.deps.tables.events.put(next);
  const thread = await submissionOfEvent(c.deps.tables, event);
  if (thread) await postMessage(c.deps.tables, thread, { from: 'applicant', kind: 'status', body: '掲載を取り下げました', createdByUserId: c.userId }, now);
  await notifyOperator(c, 'withdraw', `掲載の取り下げ: ${event.title}`, [
    '掲載者が掲載を取り下げました(すでに非公開です)。',
    '',
    `イベント: ${event.title} (${event.eventId})`,
    `事業者: ${business.name} (${business.businessId})`,
    `日時: ${now}`,
  ].join('\n'));
  return ok(toEventView(next, c, true));
}
