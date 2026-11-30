import type { Mailer, MailMessage } from '../../ports/mailer.js';

/** ローカル用。送信せず標準出力に出す。連絡先電話番号の行は端末ログに残さないよう伏せる。 */
export class ConsoleMailer implements Mailer {
  async send(message: MailMessage): Promise<void> {
    const body = message.body.replace(/^(連絡先電話番号[^:]*: ).*$/m, '$1(ローカルでは表示しません)');
    console.log(`[mail] To: ${message.to}\n[mail] From: ${message.from}\n[mail] Subject: ${message.subject}\n${body}\n`);
  }
}
