import { requireBusiness, requireOwnedEvent } from '../businessAuth.js';
import type { AuthedCtx } from '../context.js';
import { parseChanges } from '../eventFields.js';
import { ok, type ApiResponse } from '../http.js';
import { newId } from '../ids.js';
import { notifyOperator } from '../operatorMail.js';
import { PRICE_LABELS } from '../price.js';
import { postMessage, submissionOfEvent } from '../threads.js';
import type { ListingChanges, ListingRequest } from '../types.js';
import { asObject, optString, reqOneOf, reqString } from '../validation.js';

// 運営への連絡(business_listing_spec_v2.md 6章)。変更の申請と相談。返事は運営から電話で行う。

const MESSAGE_MAX = 1000;
const CHANGE_LABELS: Record<keyof ListingChanges, string> = {
  title: 'イベント名', locationName: '場所', description: '説明', priceBand: '料金', hoursNote: '時間の補足', reservationRequired: '事前の予約',
  startDate: '開始日', endDate: '終了日',
};

function changesText(ch: ListingChanges): string[] {
  return (Object.keys(ch) as (keyof ListingChanges)[]).map((k) => {
    const v = ch[k];
    const shown = k === 'priceBand' && typeof v === 'string' ? PRICE_LABELS[v as keyof typeof PRICE_LABELS]
      : k === 'reservationRequired' ? (v ? '必要' : '不要') : v ?? '(空にする)';
    return `  ${CHANGE_LABELS[k]}: ${shown}`;
  });
}

/** 掲載管理に見せる形(運営の内部の項目は出さない)。 */
function view(r: ListingRequest): Record<string, unknown> {
  return {
    requestId: r.requestId, eventId: r.eventId, type: r.type, changes: r.changes ?? null, message: r.message,
    status: r.status, createdAt: r.createdAt, resolvedAt: r.resolvedAt ?? null, operatorNote: r.operatorNote ?? null,
  };
}

export async function create(c: AuthedCtx): Promise<ApiResponse> {
  const business = await requireBusiness(c);
  const event = await requireOwnedEvent(c, business, c.params.eventId as string);
  const body = asObject(c.body);
  const type = reqOneOf(body.type, ['change', 'consult'] as const, 'type');
  const request: ListingRequest = {
    requestId: newId('req'),
    businessId: business.businessId,
    eventId: event.eventId,
    type,
    ...(type === 'change' ? { changes: parseChanges(body.changes) } : {}),
    message: type === 'consult' ? reqString(body, 'message', MESSAGE_MAX) : optString(body, 'message', MESSAGE_MAX) ?? null,
    status: 'open',
    createdByUserId: c.userId,
    createdAt: new Date().toISOString(),
  };
  await c.deps.tables.listingRequests.put(request);
  // スレッドにも並べる(operator_console_spec_v2.md 1.3)。
  const thread = await submissionOfEvent(c.deps.tables, event);
  if (thread) {
    const summary = request.changes ? ['変更の申請:', ...changesText(request.changes)].join('\n') : '相談';
    await postMessage(c.deps.tables, thread, {
      from: 'applicant', kind: 'request', requestId: request.requestId, createdByUserId: c.userId,
      body: request.message ? `${summary}\n${request.message}` : summary,
    }, request.createdAt);
  }
  await notifyOperator(c, 'requests', `${type === 'change' ? '変更の申請' : '相談'}: ${event.title}`, [
    `掲載者から${type === 'change' ? '変更の申請' : '相談'}が届きました。`,
    '',
    `連絡ID: ${request.requestId}`,
    `イベント: ${event.title} (${event.eventId})`,
    `事業者: ${business.name} (${business.businessId})`,
    `連絡先電話番号(運営確認用): ${business.contactPhone ?? '未登録'}`,
    ...(request.changes ? ['', '変更の内容:', ...changesText(request.changes)] : []),
    ...(request.message ? ['', 'メッセージ:', request.message] : []),
    '',
    '管理画面の「変更の申請」または「やりとり」で、反映・見送り・返信をしてください。',
  ].join('\n'));
  return ok({ ...view(request), threadId: thread?.submissionId ?? null }, 201);
}

/** 自分の事業者が送った連絡(新しい順)。eventId で絞り込める。 */
export async function list(c: AuthedCtx): Promise<ApiResponse> {
  const business = await requireBusiness(c);
  const eventId = c.query.eventId;
  const mine = (await c.deps.tables.listingRequests.scan())
    .filter((r) => r.businessId === business.businessId && (!eventId || r.eventId === eventId))
    .sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  return ok(mine.map(view));
}
