import { normalizePhone } from '../core/phone.js';

// 詳細ページから、そのイベントの問い合わせ先の電話番号を選ぶ(2026-12-16)。Gemini は使わない。
// 一覧のページには市役所の代表番号しか無く、AI の抽出では番号が1件も付かなかった。
// 詳細ページの「問合先」「申込先」の番号を、決まった規則で選ぶ(AI に作らせない)。

/** 電話番号らしい並び。区切りはハイフンか丸括弧。前後に数字が続くものは除く。 */
const PHONE_RE = /(?<!\d)0\d{1,4}[-(]\d{1,4}[-)]\d{3,4}(?!\d)/g;
/** 問い合わせ先・申込先を示す見出し。番号の前(INQUIRY_WINDOW 文字以内)にあれば優先する。 */
const INQUIRY_LABEL = /(問合せ|問合先|問い合わせ|問い合せ|お問合|申込先|申込み先|申し込み先|申込み・問|申込・問|連絡先)/;
const INQUIRY_WINDOW = 60;
/** 番号の直前の「Tel」「電話」。 */
const TEL_LABEL = /(tel|電話|電話番号|☎)[\s.:：]*$/i;
/** FAX の番号。「Tel/Fax」は電話として扱う。 */
const FAX_LABEL = /(fax|ファクス|ファックス|ファクシミリ)(番号)?[\s.:：]*$/i;
const TEL_FAX_LABEL = /tel\s*[/・]\s*fax[\s.:：]*$/i;
/** 番号のすぐ後の「(代表)」。代表番号は使わない。 */
const MAIN_LINE = /^\s*[(]?\s*代表/;

function digits(s: string): string {
  return s.replace(/\D/g, '');
}

/** ページの本文に出てくる電話番号の数字(一覧のページの番号を除くために使う)。 */
export function phoneDigitsIn(text: string): Set<string> {
  return new Set([...text.normalize('NFKC').matchAll(PHONE_RE)].map((m) => digits(m[0])));
}

/**
 * 詳細ページの本文から、問い合わせ先の電話番号を1つ選ぶ。無ければ null。
 * - FAX・代表番号・exclude に入っている番号(一覧のページにもある = サイト共通の番号)は使わない。
 * - 前の60文字以内に「問合先」「申込先」などがある番号を優先し、無ければ直前に「Tel」「電話」がある番号。
 * - どちらも無い、裸の番号は使わない。
 */
export function pickInquiryPhone(detailText: string, exclude: Set<string> = new Set()): string | null {
  const text = detailText.normalize('NFKC').replace(/\[https?:[^\]]*\]/g, ' ');
  let best: { rank: number; phone: string } | null = null;
  for (const m of text.matchAll(PHONE_RE)) {
    const at = m.index ?? 0;
    const before = text.slice(Math.max(0, at - INQUIRY_WINDOW), at);
    const near = text.slice(Math.max(0, at - 16), at);
    const after = text.slice(at + m[0].length, at + m[0].length + 8);
    if (FAX_LABEL.test(near) && !TEL_FAX_LABEL.test(near)) continue;
    if (MAIN_LINE.test(after)) continue;
    if (exclude.has(digits(m[0]))) continue;
    const phone = normalizePhone(m[0]);
    if (!phone) continue;
    const rank = INQUIRY_LABEL.test(before) ? 2 : TEL_LABEL.test(near) || TEL_FAX_LABEL.test(near) ? 1 : 0;
    if (rank > 0 && (!best || rank > best.rank)) best = { rank, phone };
  }
  return best?.phone ?? null;
}
