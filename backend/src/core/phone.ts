// 電話番号の扱い(AI 収集の問い合わせ先・掲載の連絡先)。2026-12-16 の決定。

/** 日本の電話番号として整える(全角→半角、区切りはハイフン)。電話番号の形でなければ null。 */
export function normalizePhone(raw: string): string | null {
  const s = raw.normalize('NFKC').trim().replace(/[‐‑–—―ー−()\s]+/g, '-').replace(/-+/g, '-').replace(/^-|-$/g, '');
  if (!/^0[0-9-]+$/.test(s)) return null;
  const digits = s.replace(/-/g, '');
  // 固定電話・携帯・IP電話は10〜11桁、フリーダイヤル(0120)は10桁、ナビダイヤル(0570)は10桁。
  if (digits.length < 10 || digits.length > 11) return null;
  return s;
}

/** 番号の数字が本文に実際に書かれているか(区切りの違いは無視)。AI が番号を作るのを防ぐ。 */
export function phoneAppearsIn(phone: string, text: string): boolean {
  const digits = phone.replace(/\D/g, '');
  const body = text.normalize('NFKC').replace(/[‐‑–—―ー−()\s.-]/g, '');
  return body.includes(digits);
}
