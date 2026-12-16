import type { Ctx } from '../context.js';
import { eventSpan, todayJst } from '../dates.js';
import { recurrenceLabel } from '../recurrence.js';
import { nextOpenDay } from '../schedule.js';
import { isPublished, toEventView } from '../eventView.js';
import { okHtml, type ApiResponse } from '../http.js';
import type { EventRecord } from '../types.js';

// GET /e/{eventId}: 共有リンクの受け口。
// アプリは1ページ(ハッシュ形式のURL)なので、LINE などがリンク先を読みに来ても全体の紹介文しか出せない。
// そこで共有リンクはこのページを指し、イベント名・日付・場所・出典を og タグで返してから、アプリの詳細画面へ転送する。
// CloudFront の /e/* がこの API に中継する(infra/lib/constructs/web.ts)。

const SITE_NAME = 'えひめファミリーナビ';
const ID_RE = /^[A-Za-z0-9_-]{1,64}$/;
const DESCRIPTION_MAX = 80;
const WEEKDAYS = ['日', '月', '火', '水', '木', '金', '土'];

/** HTML の本文・属性に安全に入れる(タイトルなどは AI 収集・利用者の入力なので必ず通す)。 */
export function escapeHtml(s: string): string {
  return s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c] as string);
}

function dateLabel(ymd: string): string {
  const d = new Date(`${ymd}T00:00:00Z`);
  return `${d.getUTCMonth() + 1}月${d.getUTCDate()}日(${WEEKDAYS[d.getUTCDay()]})`;
}

/** 「12月5日(土)〜12月13日(日) ／ 今治市公会堂 ／ 出典: www.city.imabari.ehime.jp ／ 説明…」 */
export function previewDescription(e: EventRecord): string {
  const parts: string[] = [];
  const span = eventSpan(e.startDate, e.endDate);
  if (span && e.openDates && e.recurrence && e.recurrence.type !== 'daily' && span.start !== span.end) {
    // とびとびの開催日(隔週土曜など)は、期間だけだと毎日やっているように見えるので、決まりと次の開催日を出す。
    const next = nextOpenDay(e, todayJst());
    parts.push(next ? `${recurrenceLabel(e.recurrence)} 次回 ${dateLabel(next)}` : recurrenceLabel(e.recurrence));
  } else if (span) {
    parts.push(span.start === span.end ? dateLabel(span.start) : `${dateLabel(span.start)}〜${dateLabel(span.end)}`);
  }
  if (e.locationName?.trim()) parts.push(e.locationName.trim());
  if (e.source === 'ai_collected' && e.sourceUrl) {
    try {
      parts.push(`出典: ${new URL(e.sourceUrl).host}`);
    } catch {
      // 出典URLが壊れていれば出さない。
    }
  }
  const desc = e.description?.trim();
  if (desc) parts.push(desc.length > DESCRIPTION_MAX ? `${desc.slice(0, DESCRIPTION_MAX)}…` : desc);
  return parts.join(' ／ ');
}

export function renderSharePage(opts: {
  webAppUrl: string;
  eventId: string | null;
  title: string;
  description: string;
  imageUrl: string | null;
}): string {
  const base = opts.webAppUrl;
  const appUrl = opts.eventId ? `${base}/#/event/${opts.eventId}` : `${base}/`;
  const pageUrl = opts.eventId && base ? `${base}/e/${opts.eventId}` : null;
  const image = opts.imageUrl ?? (base ? `${base}/icons/Icon-512.png` : null);
  const t = escapeHtml(opts.title);
  const d = escapeHtml(opts.description);
  const meta = [
    `<meta property="og:type" content="article">`,
    `<meta property="og:site_name" content="${SITE_NAME}">`,
    `<meta property="og:title" content="${t}">`,
    `<meta property="og:description" content="${d}">`,
    pageUrl ? `<meta property="og:url" content="${escapeHtml(pageUrl)}">` : '',
    image ? `<meta property="og:image" content="${escapeHtml(image)}">` : '',
    `<meta name="twitter:card" content="summary">`,
  ].filter(Boolean);
  const to = escapeHtml(appUrl);
  return [
    '<!DOCTYPE html>',
    '<html lang="ja"><head>',
    '<meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width, initial-scale=1">',
    `<title>${t} | ${SITE_NAME}</title>`,
    `<meta name="description" content="${d}">`,
    ...meta,
    // 人が開いたときはすぐアプリの詳細へ。LINE などのプレビュー取得は転送を追わずに上の og タグを読む。
    `<meta http-equiv="refresh" content="0;url=${to}">`,
    `<script>location.replace(${JSON.stringify(appUrl)});</script>`,
    '</head><body>',
    `<p><a href="${to}">${SITE_NAME}で「${t}」を見る</a></p>`,
    '</body></html>',
  ].join('\n');
}

export async function page(c: Ctx): Promise<ApiResponse> {
  const id = c.params.eventId ?? '';
  const event = ID_RE.test(id) ? await c.deps.tables.events.get(id) : undefined;
  const webAppUrl = c.deps.config.webAppUrl;
  if (!event || !isPublished(event)) {
    // 見つからない・非公開なら、アプリのトップへ案内するだけのページ(イベントの中身は出さない)。
    return okHtml(
      renderSharePage({ webAppUrl, eventId: null, title: SITE_NAME, description: '愛媛県のイベントを探して、予定に入れたり掲載したりできるアプリ', imageUrl: null }),
      404,
    );
  }
  const view = toEventView(event, c);
  return okHtml(renderSharePage({
    webAppUrl,
    eventId: event.eventId,
    title: event.title,
    description: previewDescription(event),
    imageUrl: typeof view.imageUrl === 'string' && view.imageUrl ? view.imageUrl : null,
  }));
}
