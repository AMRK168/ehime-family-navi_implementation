import { randomBytes } from 'node:crypto';
import { findBusinessOf } from './businessAuth.js';
import { notFound } from './http.js';
import type { Tables } from './tables.js';
import type { EventRecord, Submission, ThreadMessage, ThreadMessageFrom, ThreadMessageKind } from './types.js';

// 運営とのやりとり(operator_console_spec_v2.md 1章)。スレッドの ID は申請の ID(submissionId)。

export const MESSAGE_MAX = 1000;
/** 1つのスレッドで、申請者・事業者が1日(JST)に送れる件数。 */
export const MAX_APPLICANT_MESSAGES_PER_DAY = 30;

/** 並び順がそのまま時刻順になる ID。 */
function messageIdOf(createdAt: string): string {
  return `${createdAt}_${randomBytes(4).toString('hex')}`;
}

export interface NewMessage {
  from: ThreadMessageFrom;
  kind: ThreadMessageKind;
  body: string;
  requestId?: string;
  createdByUserId?: string;
}

/**
 * メッセージを足し、申請(スレッドの状態)の最終日時を更新する。更新後の申請を返す。
 * 呼び出し側が同じ申請を続けて保存する場合は、戻り値を使うこと(古い値で上書きしないため)。
 */
export async function postMessage(tables: Tables, submission: Submission, m: NewMessage, at = new Date().toISOString()): Promise<Submission> {
  const message: ThreadMessage = {
    threadId: submission.submissionId,
    messageId: messageIdOf(at),
    from: m.from,
    kind: m.kind,
    body: m.body,
    ...(m.requestId ? { requestId: m.requestId } : {}),
    ...(m.createdByUserId ? { createdByUserId: m.createdByUserId } : {}),
    createdAt: at,
  };
  await tables.threadMessages.put(message);
  const next: Submission = {
    ...submission,
    lastMessageAt: at,
    ...(m.from === 'applicant' ? { lastApplicantMessageAt: at } : { lastOperatorMessageAt: at }),
  };
  await tables.submissions.put(next);
  return next;
}

/** 古い順。 */
export async function messagesOf(tables: Tables, threadId: string): Promise<ThreadMessage[]> {
  return (await tables.threadMessages.query(threadId)).sort((a, b) => a.messageId.localeCompare(b.messageId));
}

/** イベントを作った申請。submissionId を持たない古いイベントは eventId で探す。 */
export async function submissionOfEvent(tables: Tables, e: EventRecord): Promise<Submission | null> {
  if (e.submissionId) return (await tables.submissions.get(e.submissionId)) ?? null;
  return (await tables.submissions.scan()).find((s) => s.eventId === e.eventId) ?? null;
}

/** そのゲストが見られるか: 申請したゲスト、または承認時の事業者の(有効な)メンバー。 */
export function canAccess(s: Submission, userId: string, businessId: string | null): boolean {
  return s.submittedByUserId === userId || (businessId !== null && s.businessId === businessId);
}

/** 見られるスレッドの申請。見られない・存在しないは同じ 404。 */
export async function requireThread(tables: Tables, threadId: string, userId: string): Promise<Submission> {
  const s = await tables.submissions.get(threadId);
  const business = await findBusinessOf(tables, userId);
  if (!s || !canAccess(s, userId, business?.businessId ?? null)) throw notFound('やりとりが見つかりませんでした');
  return s;
}
