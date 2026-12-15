import type { Ctx } from '../context.js';
import { badRequest, conflict, notFound, ok, type ApiResponse } from '../http.js';
import { MESSAGE_MAX, messagesOf, postMessage } from '../threads.js';
import { asObject, reqString } from '../validation.js';

// 運営用の運営とのやりとり・見送り・収集の記録(operator_console_spec_v2.md 1.7)。X-Admin-Key で保護。

const REASON_MAX = 500;

export async function list(c: Ctx): Promise<ApiResponse> {
  const subs = await c.deps.tables.submissions.scan();
  const out = [];
  for (const s of subs.sort((a, b) => (b.lastMessageAt ?? b.createdAt).localeCompare(a.lastMessageAt ?? a.createdAt))) {
    const last = (await messagesOf(c.deps.tables, s.submissionId)).pop();
    out.push({
      threadId: s.submissionId,
      title: s.eventDraft.title,
      submissionStatus: s.status,
      businessId: s.businessId ?? null,
      eventId: s.eventId ?? null,
      lastMessageAt: s.lastMessageAt ?? s.createdAt,
      unread: !!s.lastApplicantMessageAt && (!s.operatorReadAt || s.lastApplicantMessageAt > s.operatorReadAt),
      lastMessage: last ? { from: last.from, body: last.body.slice(0, 80) } : null,
    });
  }
  return ok(out);
}

/** メッセージ(古い順)。運営が開いたので既読にする。 */
export async function messages(c: Ctx): Promise<ApiResponse> {
  const s = await c.deps.tables.submissions.get(c.params.threadId as string);
  if (!s) throw notFound('やりとりが見つかりませんでした');
  await c.deps.tables.submissions.put({ ...s, operatorReadAt: new Date().toISOString() });
  return ok(await messagesOf(c.deps.tables, s.submissionId));
}

export async function post(c: Ctx): Promise<ApiResponse> {
  const s = await c.deps.tables.submissions.get(c.params.threadId as string);
  if (!s) throw notFound('やりとりが見つかりませんでした');
  const body = reqString(asObject(c.body), 'body', MESSAGE_MAX);
  const at = new Date().toISOString();
  const next = await postMessage(c.deps.tables, s, { from: 'operator', kind: 'text', body }, at);
  await c.deps.tables.submissions.put({ ...next, operatorReadAt: at });
  return ok({ threadId: s.submissionId, createdAt: at }, 201);
}

/** 申請を見送る。理由はスレッドで申請者に伝わる。 */
export async function rejectSubmission(c: Ctx): Promise<ApiResponse> {
  const s = await c.deps.tables.submissions.get(c.params.id as string);
  if (!s) throw notFound('申請が見つかりませんでした');
  if (s.status !== 'received') throw conflict('この申請はすでに処理済みです');
  const reason = reqString(asObject(c.body), 'reason', REASON_MAX);
  const at = new Date().toISOString();
  const rejected = { ...s, status: 'rejected' as const, rejectReason: reason, rejectedAt: at };
  await c.deps.tables.submissions.put(rejected);
  await postMessage(c.deps.tables, rejected, { from: 'system', kind: 'status', body: `今回は掲載を見送りました。理由: ${reason}` }, at);
  return ok({ submissionId: s.submissionId, status: 'rejected' });
}

/** 収集の実行の記録(新しい順)。 */
export async function collectionRuns(c: Ctx): Promise<ApiResponse> {
  const raw = c.query.limit;
  const limit = raw === undefined || raw === '' ? 20 : Number(raw);
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) throw badRequest('limit は1〜100の整数で指定してください');
  const runs = (await c.deps.tables.collectionRuns.scan()).sort((a, b) => b.startedAt.localeCompare(a.startedAt));
  return ok(runs.slice(0, limit));
}
