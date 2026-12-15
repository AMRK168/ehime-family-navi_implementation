import { randomBytes, randomUUID } from 'node:crypto';

/** evt_ / rsv_ / vst_ / sub_ などの接頭辞 + 乱数(16桁16進)。 */
export function newId(prefix: string): string {
  return `${prefix}_${randomBytes(8).toString('hex')}`;
}

export function newUuid(): string {
  return randomUUID();
}

// 0/O/1/I を除く英数字32種。32は256の約数なのでビット演算で偏りなく選べる。
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

function randomChars(length: number): string {
  const bytes = randomBytes(length);
  let out = '';
  for (const b of bytes) out += CODE_ALPHABET[b & 31];
  return out;
}

/** 引き継ぎコード LINK-XXXX-XXXX(32^8 ≒ 1.1兆通り。期限72時間・1回限り・失敗回数の制限つき)。 */
export function generateLinkCode(): string {
  return `LINK-${randomChars(4)}-${randomChars(4)}`;
}

/** 前後の空白・小文字・全角を揃える。 */
export function normalizeCode(raw: string): string {
  return raw.normalize('NFKC').trim().toUpperCase();
}
