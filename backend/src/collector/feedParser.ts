import { addDays, isRealDate } from '../core/dates.js';
import { decodeEntities, MAX_TEXT_CHARS } from './htmlToText.js';
import { MAX_DESCRIPTION_CHARS, type ExtractedCandidate } from './validate.js';

export type FeedKind = 'ical' | 'rss' | 'unknown';

export function detectFeedKind(body: string): FeedKind {
  const head = body.slice(0, 2000);
  if (/BEGIN:VCALENDAR/i.test(head)) return 'ical';
  if (/<(rss|feed|rdf:RDF)\b/i.test(head)) return 'rss';
  return 'unknown';
}

// ---------- iCal(AIを使わず直接イベント化) ----------

function unescapeIcal(v: string): string {
  return v.replace(/\\([nN,;\\])/g, (_m, c: string) => (c === 'n' || c === 'N' ? '\n' : c));
}

/** 日付(JST基準のYYYY-MM-DD)と終日かどうか。Z付きUTC時刻はJSTに直す。TZID付き・浮動時刻は記載の日付をそのまま使う。解釈できなければ null。 */
function parseIcalDate(value: string | undefined): { date: string; allDay: boolean } | null {
  if (!value) return null;
  const m = /^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$/.exec(value.trim());
  if (!m) return null;
  const allDay = m[4] === undefined;
  let date = `${m[1]}-${m[2]}-${m[3]}`;
  if (m[7] === 'Z') {
    const jst = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5])) + 9 * 3600 * 1000);
    date = jst.toISOString().slice(0, 10);
  }
  return isRealDate(date) ? { date, allDay } : null;
}

function truncate(s: string, max: number): string {
  const t = s.replace(/\s+/g, ' ').trim();
  return t.length > max ? `${t.slice(0, max - 1)}…` : t;
}

function httpUrlOrEmpty(v: string | undefined): string {
  return v && /^https?:\/\//i.test(v.trim()) ? v.trim() : '';
}

export interface IcalResult {
  events: ExtractedCandidate[];
  /** RRULE を持つ定例イベント(日付が確定しないため対象外)の数 */
  recurringSkipped: number;
}

/**
 * VEVENT の SUMMARY/DTSTART/DTEND/LOCATION/DESCRIPTION/URL を直接イベント化する。
 * 説明は要約せず先頭120字に切り詰める。終日イベントの DTEND は排他的なので1日戻す。
 */
export function parseIcal(body: string): IcalResult {
  const lines = body.replace(/\r?\n[ \t]/g, '').split(/\r?\n/);
  const events: ExtractedCandidate[] = [];
  let recurringSkipped = 0;
  let props: Map<string, string> | null = null;

  for (const line of lines) {
    const upper = line.trim().toUpperCase();
    if (upper === 'BEGIN:VEVENT') {
      props = new Map();
      continue;
    }
    if (upper === 'END:VEVENT' && props) {
      const start = parseIcalDate(props.get('DTSTART'));
      const end = parseIcalDate(props.get('DTEND'));
      if (props.has('RRULE')) {
        recurringSkipped++;
      } else {
        let endDate = start?.date ?? '';
        if (start && end && end.date >= start.date) {
          endDate = end.allDay && end.date > start.date ? addDays(end.date, -1) : end.date;
        }
        events.push({
          isEvent: true,
          eventType: 'other',
          title: unescapeIcal(props.get('SUMMARY') ?? '').trim(),
          startDate: start?.date ?? '',
          endDate,
          locationName: truncate(unescapeIcal(props.get('LOCATION') ?? ''), 100),
          description: truncate(unescapeIcal(props.get('DESCRIPTION') ?? ''), MAX_DESCRIPTION_CHARS),
          confidence: 1,
          sourceDetailUrl: httpUrlOrEmpty(props.get('URL')),
        });
      }
      props = null;
      continue;
    }
    if (!props) continue;
    const colon = line.indexOf(':');
    if (colon < 0) continue;
    const key = (line.slice(0, colon).split(';')[0] ?? '').toUpperCase();
    if (!props.has(key)) props.set(key, line.slice(colon + 1));
  }
  return { events, recurringSkipped };
}

// ---------- RSS / Atom(本文化して Gemini に渡す) ----------

export interface FeedItem {
  title: string;
  link: string;
  date: string;
  body: string;
}

function cleanXmlText(s: string): string {
  const noCdata = s.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1');
  const text = decodeEntities(noCdata).replace(/<[^>]+>/g, ' ');
  return decodeEntities(text).replace(/\s+/g, ' ').trim();
}

function tagText(xml: string, names: string[]): string {
  for (const name of names) {
    const m = new RegExp(`<${name}\\b[^>]*>([\\s\\S]*?)</${name}>`, 'i').exec(xml);
    if (m?.[1]) return cleanXmlText(m[1]);
  }
  return '';
}

function itemLink(xml: string): string {
  const atom = /<link\b[^>]*\bhref\s*=\s*"([^"]+)"[^>]*>/i.exec(xml);
  if (atom?.[1]) return decodeEntities(atom[1]);
  return tagText(xml, ['link']);
}

/** <item>(RSS)/<entry>(Atom) を取り出す。 */
export function parseFeedItems(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  for (const m of xml.matchAll(/<(item|entry)\b[\s\S]*?<\/\1>/gi)) {
    const block = m[0];
    items.push({
      title: tagText(block, ['title']),
      link: itemLink(block),
      date: tagText(block, ['pubDate', 'published', 'updated', 'dc:date']),
      body: tagText(block, ['content:encoded', 'description', 'summary', 'content']).slice(0, 1500),
    });
  }
  return items;
}

/** AIに渡すテキスト(最大12000文字)。 */
export function feedItemsToText(items: FeedItem[]): string {
  const text = items
    .map((i) => [`タイトル: ${i.title}`, i.link ? `URL: [${i.link}]` : '', i.date ? `公開日: ${i.date}` : '', `本文: ${i.body}`]
      .filter(Boolean)
      .join('\n'))
    .join('\n\n---\n\n');
  return text.slice(0, MAX_TEXT_CHARS);
}
