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

/** LISTER-XXXX-XXXX */
export function generateListerCode(): string {
  return `LISTER-${randomChars(4)}-${randomChars(4)}`;
}

export function normalizeListerCode(raw: string): string {
  return raw.trim().toUpperCase();
}
