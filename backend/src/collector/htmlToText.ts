/**
 * AIに渡す本文の最大文字数。
 * 12000 では、サイト共通メニューが長いページ(宇和島市は本文の前に約19000文字のメニュー)で
 * 本文が丸ごと切れて 0件になった(2026-11-11)。本文の開始位置を検出して前を捨てたうえで、余裕を持たせる。
 */
export const MAX_TEXT_CHARS = 20_000;

/** 本文の開始を示す行(自治体CMSに多い「本文」「本文ここから」)。 */
const CONTENT_START_LINE = /^(本文|本文ここから|メインコンテンツ)$/;
/** 開始位置より後に、これだけ本文が残るときだけ前を捨てる(誤検出で本文を失わないため)。 */
const MIN_CONTENT_AFTER_START = 300;

const NAMED_ENTITIES: Record<string, string> = {
  nbsp: ' ', amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", '#39': "'",
};

export function decodeEntities(s: string): string {
  return s.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (whole, name: string) => {
    const lower = name.toLowerCase();
    if (lower in NAMED_ENTITIES) return NAMED_ENTITIES[lower] as string;
    const code = lower.startsWith('#x') ? parseInt(lower.slice(2), 16) : lower.startsWith('#') ? parseInt(lower.slice(1), 10) : NaN;
    return Number.isFinite(code) && code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : whole;
  });
}

function absoluteHttpUrl(href: string, baseUrl: string | undefined): string | null {
  try {
    const u = new URL(decodeEntities(href), baseUrl);
    return u.protocol === 'http:' || u.protocol === 'https:' ? u.href : null;
  } catch {
    return null;
  }
}

/**
 * AIに渡す本文を作る(backend_spec 8.5.6: HTML全文は渡さない)。
 * script/style/nav/header/footer/aside/form 等を除去 → リンク先を残してタグ除去 → 空白圧縮 →
 * 本文の開始行があればその前(共通メニュー)を捨てる(先頭のページタイトルは残す) → MAX_TEXT_CHARS まで。
 * リンクは `表示文字 [URL]` の形で残す(詳細ページURLを sourceDetailUrl に使うため)。
 */
export function htmlToText(html: string, baseUrl?: string, maxChars = MAX_TEXT_CHARS): string {
  let s = html.replace(/<!--[\s\S]*?-->/g, ' ');
  s = s.replace(/<(script|style|nav|header|footer|aside|form|noscript|svg|iframe)\b[\s\S]*?<\/\1\s*>/gi, ' ');
  s = s.replace(/<a\b[^>]*?\bhref\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*>([\s\S]*?)<\/a\s*>/gi, (_m, d: string, sq: string, inner: string) => {
    const url = absoluteHttpUrl(d ?? sq ?? '', baseUrl);
    return url ? `${inner} [${url}] ` : inner;
  });
  s = s.replace(/<(br|\/p|\/div|\/li|\/tr|\/h[1-6]|\/section|\/article|\/table|\/ul|\/ol|\/dd|\/dt)\b[^>]*>/gi, '\n');
  s = s.replace(/<\/(td|th)\b[^>]*>/gi, ' ');
  s = s.replace(/<[^>]+>/g, '');
  s = decodeEntities(s);
  const lines = s
    .split('\n')
    .map((line) => line.replace(/[ \t\u3000\u00a0]+/g, ' ').trim())
    .filter((line) => line !== '');
  const start = lines.findIndex((line) => CONTENT_START_LINE.test(line));
  const body = start > 0 && lines.slice(start).join('\n').length >= MIN_CONTENT_AFTER_START ? [lines[0] as string, ...lines.slice(start)] : lines;
  s = body.join('\n');
  return s.length > maxChars ? s.slice(0, maxChars) : s;
}
