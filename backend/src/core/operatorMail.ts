import type { Ctx } from './context.js';

/**
 * 運営への通知メール。送信に失敗しても呼び出し元の処理は成功扱いにする(保存済みのデータは運営用 API で見られる)。
 * 連絡先などをログに出さないよう、失敗時のログには label だけを出す。
 */
export async function notifyOperator(c: Pick<Ctx, 'deps'>, label: string, subject: string, body: string): Promise<void> {
  try {
    const { operatorEmail, senderEmail } = c.deps.config;
    if (!operatorEmail || !senderEmail) throw new Error('OPERATOR_EMAIL / SENDER_EMAIL が未設定です');
    const oneLine = subject.replace(/[\r\n]+/g, ' ');
    await c.deps.mailer.send({ to: operatorEmail, from: senderEmail, subject: `[えひめファミリーナビ] ${oneLine}`.slice(0, 200), body });
  } catch (err) {
    console.warn(`[${label}] 運営への通知メールを送れませんでした: ${err instanceof Error ? err.message : String(err)}`);
  }
}
