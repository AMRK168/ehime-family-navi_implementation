import { findBusinessOf } from '../businessAuth.js';
import type { AuthedCtx } from '../context.js';
import { todayJst } from '../dates.js';
import { ApiError, ok, type ApiResponse } from '../http.js';
import { notifyOperator } from '../operatorMail.js';
import { canAccess, MAX_APPLICANT_MESSAGES_PER_DAY, MESSAGE_MAX, messagesOf, postMessage, requireThread } from '../threads.js';
import { isExpired } from '../eventView.js';
import type { EventRecord, Submission, ThreadMessage } from '../types.js';
import { asObject, reqString } from '../validation.js';

// 利用者側の運営とのやりとり(operator_console_spec_v2.md 1.6)。権限はゲスト ID だけで判定する。

export type ThreadStatus = 'received' | 'published' | 'rejected' | 'withdrawn' | 'suspended' | 'ended';

/**
 * 利用者に見せる申請の状態。承認済みの申請は、できたイベントの今の状態を見る(2026-12-15。取り下げた掲載が「掲載中」と出ていた)。
 * withdrawn = 掲載者が取り下げた / suspended = 運営が事業者を停止した / ended = 掲載期間が過ぎた。
 */
function statusOf(s: Submission, e: EventRecord | undefined): ThreadStatus {
  if (s.status === 'rejected') return 'rejected';
  if (s.status === 'received') return 'received';
  if (!e) return 'published';
  if (e.submissionStatus === 'withdrawn') return 'withdrawn';
  if (e.businessSuspended) return 'suspended';
  if (isExpired(e)) return 'ended';
  return 'published';
}

function messageView(m: ThreadMessage, userId: string): Record<string, unknown> {
  return {
    messageId: m.messageId,
    from: m.from,
    kind: m.kind,
    body: m.body,
    requestId: m.requestId ?? null,
    createdAt: m.createdAt,
    // 同じ事業者のほかの端末が送ったものも applicant。自分の端末が送ったかだけ伝える(ゲスト ID は出さない)。
    mine: m.createdByUserId === userId,
  };
}

/** 自分が見られるスレッドの一覧(新しい順)。本文は含めない(未読の確認に使うため軽くする)。 */
export async function list(c: AuthedCtx): Promise<ApiResponse> {
  const business = await findBusinessOf(c.deps.tables, c.userId);
  const mine = (await c.deps.tables.submissions.scan())
    .filter((s) => canAccess(s, c.userId, business?.businessId ?? null))
    .sort((a, b) => (b.lastMessageAt ?? b.createdAt).localeCompare(a.lastMessageAt ?? a.createdAt));
  const events = new Map<string, EventRecord>();
  for (const s of mine) {
    const e = s.eventId ? await c.deps.tables.events.get(s.eventId) : null;
    if (e) events.set(e.eventId, e);
  }
  return ok(mine.map((s) => ({
    threadId: s.submissionId,
    title: s.eventDraft.title,
    submissionStatus: statusOf(s, s.eventId ? events.get(s.eventId) : undefined),
    eventId: s.eventId ?? null,
    createdAt: s.createdAt,
    lastMessageAt: s.lastMessageAt ?? s.createdAt,
    lastOperatorMessageAt: s.lastOperatorMessageAt ?? null,
  })));
}

export async function messages(c: AuthedCtx): Promise<ApiResponse> {
  const s = await requireThread(c.deps.tables, c.params.threadId as string, c.userId);
  return ok((await messagesOf(c.deps.tables, s.submissionId)).map((m) => messageView(m, c.userId)));
}

/** 申請者・事業者のメッセージ。1日30件まで。運営にメールで知らせる。 */
export async function post(c: AuthedCtx): Promise<ApiResponse> {
  const s = await requireThread(c.deps.tables, c.params.threadId as string, c.userId);
  const body = reqString(asObject(c.body), 'body', MESSAGE_MAX);
  const today = todayJst();
  const sentToday = (await messagesOf(c.deps.tables, s.submissionId))
    .filter((m) => m.from === 'applicant' && todayJst(new Date(m.createdAt)) === today).length;
  if (sentToday >= MAX_APPLICANT_MESSAGES_PER_DAY) {
    throw new ApiError('RATE_LIMITED', 429, `1日に送れるのは${MAX_APPLICANT_MESSAGES_PER_DAY}件までです。明日以降にお送りください`);
  }
  const at = new Date().toISOString();
  await postMessage(c.deps.tables, s, { from: 'applicant', kind: 'text', body, createdByUserId: c.userId }, at);
  await notifyOperator(c, 'threads', `メッセージ: ${s.eventDraft.title}`, [
    '申請者・事業者からメッセージが届きました。管理画面の「やりとり」で返信してください。',
    '',
    `スレッド(申請ID): ${s.submissionId}`,
    `イベント: ${s.eventDraft.title}`,
    '',
    body.length > 200 ? `${body.slice(0, 200)}…` : body,
  ].join('\n'));
  const created = (await messagesOf(c.deps.tables, s.submissionId)).filter((m) => m.createdAt === at && m.from === 'applicant').pop();
  return ok(created ? messageView(created, c.userId) : { createdAt: at }, 201);
}
