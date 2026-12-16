import { findBusinessOf } from '../businessAuth.js';
import type { AuthedCtx } from '../context.js';
import { parseDraft } from '../eventFields.js';
import { badRequest, ok, type ApiResponse } from '../http.js';
import { newId } from '../ids.js';
import { notifyOperator } from '../operatorMail.js';
import { postMessage } from '../threads.js';
import { PRICE_LABELS } from '../price.js';
import { recurrenceLabel } from '../recurrence.js';
import { closedLabel, hoursLabel } from '../schedule.js';
import type { Submission } from '../types.js';
import { asObject, optString, reqBoolean, reqString } from '../validation.js';

// 掲載申請。連絡先は申請(submissions)と運営メールにだけ置く。属性・ログとは結合しない。

const PHONE_RE = /^\+?[0-9()\- ]+$/;

function parsePhone(raw: string): string {
  const digits = raw.replace(/\D/g, '');
  if (!PHONE_RE.test(raw) || digits.length < 10 || digits.length > 13) {
    throw badRequest('applicantContact は電話番号(数字・ハイフン)で指定してください');
  }
  return raw;
}

function mailSummary(s: Submission): { subject: string; body: string } {
  const d = s.eventDraft;
  return {
    subject: `${s.previousEventId ? '再申請' : '掲載申請'}: ${d.title}`,
    body: [
      '新しい掲載申請が届きました。',
      '',
      `申請ID: ${s.submissionId}`,
      `受付日時: ${s.createdAt}`,
      ...(s.previousEventId ? [`再申請(元のイベント): ${s.previousEventId}`] : []),
      `イベント名: ${d.title}`,
      `開催期間: ${d.startDate} 〜 ${d.endDate}`,
      `開催日: ${recurrenceLabel(d.recurrence)}(${d.openDates.length}日。最初 ${d.openDates[0] ?? '-'}、最後 ${d.openDates.at(-1) ?? '-'})`,
      `時間: ${hoursLabel(d.hours)}${d.hoursNote ? `(${d.hoursNote})` : ''}`,
      `事前の予約: ${d.reservationRequired ? '必要' : '不要'}`,
      `お休み: ${closedLabel(d)}`,
      `料金(1人あたり): ${PRICE_LABELS[d.priceBand]}`,
      `場所: ${d.locationName}`,
      `ホームページ: ${d.websiteUrl ?? 'なし'}`,
      `説明: ${d.description}`,
      `画像: ${d.imageKey ?? 'なし'}`,
      '',
      `連絡先電話番号(運営確認用): ${s.applicantContact}`,
      `電話番号の掲載: ${s.phonePublishAllowed ? '許可する' : '許可しない'}`,
      '',
      '承認は POST /admin/submissions/{id}/approve で行ってください(申請したアカウントに事業者の権限が付きます)。',
    ].join('\n'),
  };
}

export async function create(c: AuthedCtx): Promise<ApiResponse> {
  const body = asObject(c.body);
  const eventDraft = parseDraft(asObject(body.eventDraft, 'eventDraft'));
  const submission: Submission = {
    submissionId: newId('sub'),
    eventDraft,
    applicantContact: parsePhone(reqString(body, 'applicantContact', 30)),
    phonePublishAllowed: reqBoolean(body, 'phonePublishAllowed'),
    status: 'received',
    submittedByUserId: c.userId,
    createdAt: new Date().toISOString(),
  };
  // 再申請(掲載管理の「再申請」)。元のイベントが自分の事業者のものなら記録する(運営の確認の参考。権限の判定には使わない)。
  const previous = optString(body, 'previousEventId', 100);
  if (previous) {
    const owner = await findBusinessOf(c.deps.tables, c.userId);
    const prevEvent = owner ? await c.deps.tables.events.get(previous) : undefined;
    if (owner && prevEvent?.ownerBusinessId === owner.businessId) submission.previousEventId = previous;
  }
  await c.deps.tables.submissions.put(submission);
  await postMessage(c.deps.tables, submission, { from: 'system', kind: 'status', body: '申請を受け付けました。運営が内容を確認します' }, submission.createdAt);

  // メール送信に失敗しても申請の保存は成功扱い(取りこぼし防止)。連絡先をログに出さない。
  const mail = mailSummary(submission);
  await notifyOperator(c, `submissions ${submission.submissionId}`, mail.subject, mail.body);
  return ok({ submissionId: submission.submissionId, status: submission.status }, 201);
}
