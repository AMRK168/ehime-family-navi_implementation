import { BUSINESS_LINK_TTL_HOURS } from '../constants.js';
import type { Ctx } from '../context.js';
import { assertDateOrder, keepRecurrence } from '../eventFields.js';
import { DAILY, requireOpenDates } from '../recurrence.js';
import { UNKNOWN_HOURS } from '../schedule.js';
import { badRequest, conflict, notFound, ok, type ApiResponse } from '../http.js';
import { generateLinkCode } from '../ids.js';
import type { EventRecord, ListingRequest } from '../types.js';
import { postMessage, submissionOfEvent } from '../threads.js';
import { isObject, optString, reqOneOf } from '../validation.js';

// 運営用: 事業者・引き継ぎコード・掲載者からの連絡(business_listing_spec_v2.md 4・6章)。X-Admin-Key で保護。

const MAX_CODE_ATTEMPTS = 5;
const REQUEST_STATUSES = ['open', 'applied', 'rejected', 'answered'] as const;

/** 事業者の一覧(連絡先・メンバーを含む。運営確認用)。 */
export async function listBusinesses(c: Ctx): Promise<ApiResponse> {
  const [businesses, events] = await Promise.all([c.deps.tables.businesses.scan(), c.deps.tables.events.scan()]);
  const out = [];
  for (const b of businesses.sort((x, y) => y.createdAt.localeCompare(x.createdAt))) {
    const members = [];
    for (const userId of b.memberUserIds) {
      const g = await c.deps.tables.guests.get(userId);
      members.push({ userId, lastSeenAt: g?.lastSeenAt ?? null });
    }
    out.push({ ...b, members, eventIds: events.filter((e) => e.ownerBusinessId === b.businessId).map((e) => e.eventId) });
  }
  return ok(out);
}

async function activeBusiness(c: Ctx) {
  const b = await c.deps.tables.businesses.get(c.params.id as string);
  if (!b) throw notFound('事業者が見つかりませんでした');
  if (b.status !== 'active') throw conflict('この事業者は停止されています');
  return b;
}

/** 引き継ぎコードを発行する(1回限り・72時間)。 */
export async function issueLinkCode(c: Ctx): Promise<ApiResponse> {
  const b = await activeBusiness(c);
  for (let i = 0; i < MAX_CODE_ATTEMPTS; i++) {
    const code = generateLinkCode();
    if (await c.deps.tables.businessLinks.get(code)) continue;
    const now = new Date();
    const expiresAt = new Date(now.getTime() + BUSINESS_LINK_TTL_HOURS * 3600_000).toISOString();
    await c.deps.tables.businessLinks.put({ code, businessId: b.businessId, createdAt: now.toISOString(), expiresAt });
    return ok({ code, businessId: b.businessId, expiresAt }, 201);
  }
  throw new Error('引き継ぎコードの採番に失敗しました');
}

/** メンバー(端末)を外す。 */
export async function removeMember(c: Ctx): Promise<ApiResponse> {
  const b = await activeBusiness(c);
  const userId = c.params.userId as string;
  if (!b.memberUserIds.includes(userId)) throw notFound('この端末はメンバーではありません');
  const next = { ...b, memberUserIds: b.memberUserIds.filter((u) => u !== userId) };
  await c.deps.tables.businesses.put(next);
  return ok({ businessId: b.businessId, memberUserIds: next.memberUserIds });
}

/** 事業者の掲載を公開・非公開にし、その事業者のやりとりに知らせを書く。 */
async function setListingsHidden(c: Ctx, businessId: string, hidden: boolean, notice: string | null, at: string): Promise<number> {
  let n = 0;
  for (const e of await c.deps.tables.events.scan()) {
    if (e.ownerBusinessId !== businessId || !!e.businessSuspended === hidden) continue;
    const next = { ...e, updatedAt: at };
    if (hidden) next.businessSuspended = true;
    else delete next.businessSuspended;
    await c.deps.tables.events.put(next);
    n++;
  }
  if (notice) {
    for (const s of await c.deps.tables.submissions.scan()) {
      if (s.businessId === businessId) await postMessage(c.deps.tables, s, { from: 'system', kind: 'status', body: notice }, at);
    }
  }
  return n;
}

/**
 * 事業者を停止する。メンバーの権限は止まり(掲載管理が消える)、掲載はすべて非公開になる。
 * メンバーとデータは残すので、再開(reactivate)で元に戻せる。停止中にもう一度呼ぶと、掲載の非公開だけをやり直す。
 */
export async function suspendBusiness(c: Ctx): Promise<ApiResponse> {
  const b = await c.deps.tables.businesses.get(c.params.id as string);
  if (!b) throw notFound('事業者が見つかりませんでした');
  const at = new Date().toISOString();
  const wasActive = b.status === 'active';
  if (b.status !== 'suspended') await c.deps.tables.businesses.put({ ...b, status: 'suspended', suspendedAt: at });
  const hidden = await setListingsHidden(c, b.businessId, true, wasActive ? '運営が事業者の登録を停止しました。掲載を止めています。このやりとりは引き続き使えます' : null, at);
  return ok({ businessId: b.businessId, status: 'suspended', listingsHidden: hidden });
}

/**
 * 停止・失効した事業者を再開する。掲載を公開に戻す(掲載期間・取り下げはそのまま)。
 * メンバーが残っていなければ(失効・旧い停止)、その事業者の申請をしたゲストを戻す。
 */
export async function reactivateBusiness(c: Ctx): Promise<ApiResponse> {
  const b = await c.deps.tables.businesses.get(c.params.id as string);
  if (!b) throw notFound('事業者が見つかりませんでした');
  if (b.status === 'active') throw conflict('この事業者は停止されていません');
  const at = new Date().toISOString();
  const submitters = (await c.deps.tables.submissions.scan()).filter((s) => s.businessId === b.businessId).map((s) => s.submittedByUserId);
  const memberUserIds = b.memberUserIds.length > 0 ? b.memberUserIds : [...new Set(submitters)];
  const { suspendedAt: _s, revokedAt: _r, ...rest } = b;
  await c.deps.tables.businesses.put({ ...rest, status: 'active', memberUserIds, lastActiveAt: at });
  const shown = await setListingsHidden(c, b.businessId, false, '運営が事業者の登録を再開しました。掲載を公開に戻しました', at);
  return ok({ businessId: b.businessId, status: 'active', memberUserIds, listingsShown: shown });
}

export async function listRequests(c: Ctx): Promise<ApiResponse> {
  const status = c.query.status ? reqOneOf(c.query.status, REQUEST_STATUSES, 'status') : undefined;
  const all = await c.deps.tables.listingRequests.scan();
  return ok(all.filter((r) => !status || r.status === status).sort((a, b) => b.createdAt.localeCompare(a.createdAt)));
}

async function openRequest(c: Ctx): Promise<ListingRequest> {
  const r = await c.deps.tables.listingRequests.get(c.params.id as string);
  if (!r) throw notFound('連絡が見つかりませんでした');
  if (r.status !== 'open') throw conflict('この連絡はすでに処理済みです');
  return r;
}

function noteOf(c: Ctx): string | null {
  return optString(isObject(c.body) ? c.body : {}, 'note', 500) ?? null;
}

/** 変更の申請の内容をイベントに反映する。終了日は掲載期間の上限(expiresAt)を超えられない。 */
function applyChanges(e: EventRecord, r: ListingRequest, now: string): EventRecord {
  const ch = r.changes ?? {};
  const next: EventRecord = { ...e, updatedAt: now };
  if (ch.title !== undefined) next.title = ch.title;
  if (ch.locationName !== undefined) next.locationName = ch.locationName;
  if (ch.description !== undefined) next.description = ch.description;
  if (ch.priceBand !== undefined) next.priceBand = ch.priceBand;
  if (ch.hoursNote !== undefined) next.hoursNote = ch.hoursNote;
  if (ch.reservationRequired !== undefined) next.reservationRequired = ch.reservationRequired;
  if (ch.websiteUrl !== undefined) next.websiteUrl = ch.websiteUrl;
  if (ch.startDate !== undefined || ch.endDate !== undefined) {
    const start = ch.startDate ?? (e.startDate as string);
    const end = ch.endDate ?? e.endDate ?? start;
    assertDateOrder(start, end);
    if (e.expiresAt && end > e.expiresAt) throw badRequest(`終了日が掲載期間の上限(${e.expiresAt})を超えます。再申請で受け付けてください`);
    next.startDate = start;
    next.endDate = end;
    next.displayDeadline = end;
    next.closedDates = (e.closedDates ?? []).filter((d) => d >= start && d <= end);
    next.recurrence = keepRecurrence(e.recurrence ?? DAILY, start, end);
    next.openDates = requireOpenDates({ startDate: start, endDate: end, recurrence: next.recurrence, hours: e.hours ?? UNKNOWN_HOURS, closedDates: next.closedDates });
  }
  return next;
}

/** 連絡の結果を、そのイベントのスレッドに書く(スレッドが見つからなければ書かない)。 */
async function postResult(c: Ctx, r: ListingRequest, text: string, note: string | null, at: string): Promise<void> {
  const e = await c.deps.tables.events.get(r.eventId);
  const s = e ? await submissionOfEvent(c.deps.tables, e) : null;
  if (!s) return;
  await postMessage(c.deps.tables, s, { from: 'system', kind: 'status', body: note ? `${text}\n${note}` : text, requestId: r.requestId }, at);
}

/** 承認: 変更の申請なら内容をイベントに反映して applied、相談なら answered。 */
export async function approveRequest(c: Ctx): Promise<ApiResponse> {
  const r = await openRequest(c);
  const now = new Date().toISOString();
  if (r.type === 'change') {
    const e = await c.deps.tables.events.get(r.eventId);
    if (!e) throw notFound('イベントが見つかりませんでした');
    await c.deps.tables.events.put(applyChanges(e, r, now));
  }
  const note = noteOf(c);
  const next: ListingRequest = { ...r, status: r.type === 'change' ? 'applied' : 'answered', resolvedAt: now, operatorNote: note };
  await c.deps.tables.listingRequests.put(next);
  await postResult(c, r, r.type === 'change' ? '変更を反映しました' : '回答しました', note, now);
  return ok(next);
}

/** 見送り。 */
export async function rejectRequest(c: Ctx): Promise<ApiResponse> {
  const r = await openRequest(c);
  const now = new Date().toISOString();
  const note = noteOf(c);
  const next: ListingRequest = { ...r, status: 'rejected', resolvedAt: now, operatorNote: note };
  await c.deps.tables.listingRequests.put(next);
  await postResult(c, r, r.type === 'change' ? '変更を見送りました' : '相談への対応を終えました', note, now);
  return ok(next);
}
