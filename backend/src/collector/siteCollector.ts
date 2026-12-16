import { createHash } from 'node:crypto';
import type { SourceSite } from '../core/types.js';
import { CollectError } from './errors.js';
import { detectFeedKind, feedItemsToText, parseFeedItems, parseIcal } from './feedParser.js';
import { htmlToText } from './htmlToText.js';
import type { CollectServices } from './services.js';

export type Acquired =
  /** listText: 一覧の本文(詳細ページで電話を探すときに使う)。iCal は null。 */
  | { kind: 'unchanged'; hash: string; listText: string | null }
  | {
      kind: 'candidates';
      hash: string;
      candidates: unknown[];
      /** AIが返した詳細URLが実在するか確かめる元のテキスト。iCal は配信元の値なので null(そのまま信頼)。 */
      urlSource: string | null;
    };

function sha256(s: string): string {
  return createHash('sha256').update(s).digest('hex');
}

/**
 * 1サイト分の「取得 → 本文化 → (必要なら)AI抽出」。
 * 内容ハッシュ(AIに渡す本文 / iCal は解析結果)が前回と同じなら AI を呼ばずに終了する。
 */
export async function acquire(site: SourceSite, services: CollectServices, today: string): Promise<Acquired> {
  const page = await services.fetchPage(site.url);

  let text: string;
  if (site.fetchType === 'feed') {
    const kind = detectFeedKind(page.body);
    if (kind === 'ical') {
      const { events } = parseIcal(page.body);
      const json = JSON.stringify(events);
      const hash = sha256(json);
      if (hash === site.lastContentHash) return { kind: 'unchanged', hash, listText: null };
      return { kind: 'candidates', hash, candidates: events, urlSource: null };
    }
    if (kind === 'unknown') throw new CollectError('parse', 'フィード形式(iCal / RSS / Atom)を判定できません');
    const items = parseFeedItems(page.body);
    if (items.length === 0) throw new CollectError('parse', 'フィードに item / entry がありません');
    text = feedItemsToText(items);
  } else {
    text = htmlToText(page.body, page.url);
  }
  if (text === '') throw new CollectError('parse', 'ページから本文を取り出せませんでした');

  const hash = sha256(text);
  if (hash === site.lastContentHash) return { kind: 'unchanged', hash, listText: text };
  const candidates = await services.extract(text, { today, siteName: site.name });
  return { kind: 'candidates', hash, candidates, urlSource: text };
}
