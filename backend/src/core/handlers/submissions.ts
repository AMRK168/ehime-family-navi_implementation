import type { AuthedCtx } from '../context.js';
import { parseDraft } from '../eventFields.js';
import { badRequest, ok, type ApiResponse } from '../http.js';
import { newId } from '../ids.js';
import type { Submission } from '../types.js';
import { asObject, reqBoolean, reqString } from '../validation.js';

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
  const oneLine = (t: string) => t.replace(/[\r\n]+/g, ' ');
  return {
    subject: `[えひめファミリーナビ] 掲載申請: ${oneLine(d.title)}`.slice(0, 200),
    body: [
      '新しい掲載申請が届きました。',
      '',
      `申請ID: ${s.submissionId}`,
      `受付日時: ${s.createdAt}`,
      `イベント名: ${d.title}`,
      `開催: ${d.startDate} 〜 ${d.endDate}`,
      `場所: ${d.locationName}`,
      `説明: ${d.description}`,
      `画像: ${d.imageKey ?? 'なし'}`,
      '',
      `連絡先電話番号(運営確認用): ${s.applicantContact}`,
      `電話番号の掲載: ${s.phonePublishAllowed ? '許可する' : '許可しない'}`,
      '',
      '承認は POST /admin/submissions/{id}/approve で行ってください。',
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
  await c.deps.tables.submissions.put(submission);

  // メール送信に失敗しても申請の保存は成功扱い(取りこぼし防止)。連絡先をログに出さない。
  try {
    const { operatorEmail, senderEmail } = c.deps.config;
    if (!operatorEmail || !senderEmail) throw new Error('OPERATOR_EMAIL / SENDER_EMAIL が未設定です');
    await c.deps.mailer.send({ to: operatorEmail, from: senderEmail, ...mailSummary(submission) });
  } catch (err) {
    console.warn(`[submissions] 運営への通知メールを送れませんでした (${submission.submissionId}): ${err instanceof Error ? err.message : String(err)}`);
  }
  return ok({ submissionId: submission.submissionId, status: submission.status }, 201);
}
