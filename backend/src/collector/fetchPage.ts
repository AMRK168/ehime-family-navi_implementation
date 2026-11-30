import { CollectError, errorMessage } from './errors.js';
import { isPathAllowed, parseRobots, type RobotsRule } from './robots.js';

export const FETCH_TIMEOUT_MS = 15_000;
const MAX_BODY_BYTES = 5 * 1024 * 1024;
export const ROBOTS_AGENT_TOKEN = 'EventCollector';

export interface FetchedPage {
  url: string;
  contentType: string;
  body: string;
}

export function buildUserAgent(operatorContact: string): string {
  const who = operatorContact ? `EhimeFamilyNavi-Experiment (contact: ${operatorContact})` : 'EhimeFamilyNavi-Experiment';
  return `${who} ${ROBOTS_AGENT_TOKEN}/1.0`;
}

/** Content-Type の charset、無ければ先頭の <meta charset>、それも無ければ UTF-8 で復号する。 */
export function decodeBody(buf: Uint8Array, contentType: string): string {
  const fromHeader = /charset=["']?([\w-]+)/i.exec(contentType)?.[1];
  const sniffed = /<meta[^>]+charset=["']?([\w-]+)/i.exec(Buffer.from(buf.subarray(0, 2048)).toString('latin1'))?.[1];
  const label = fromHeader ?? sniffed ?? 'utf-8';
  try {
    return new TextDecoder(label).decode(buf);
  } catch {
    return new TextDecoder('utf-8').decode(buf);
  }
}

async function get(url: string, userAgent: string, fetchImpl: typeof fetch): Promise<Response> {
  return fetchImpl(url, {
    headers: { 'User-Agent': userAgent, Accept: '*/*' },
    redirect: 'follow',
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
  });
}

/**
 * robots.txt を尊重するページ取得。robots.txt は RFC 9309 に従い、
 * 取得できた(2xx)→規則に従う / 4xx→制限なし / 5xx・通信失敗→取得しない(安全側)。
 * オリジンごとの robots 規則は取得器の生存期間中キャッシュする。
 */
export function createPageFetcher(userAgent: string, fetchImpl: typeof fetch = fetch): (url: string) => Promise<FetchedPage> {
  const robotsCache = new Map<string, RobotsRule[]>();

  async function robotsFor(origin: string): Promise<RobotsRule[]> {
    const cached = robotsCache.get(origin);
    if (cached) return cached;
    let res: Response;
    try {
      res = await get(`${origin}/robots.txt`, userAgent, fetchImpl);
    } catch (err) {
      throw new CollectError('robots', `robots.txt を取得できないため取得しません: ${errorMessage(err)}`);
    }
    let rules: RobotsRule[] = [];
    if (res.ok) rules = parseRobots(await res.text(), ROBOTS_AGENT_TOKEN);
    else if (res.status >= 500) throw new CollectError('robots', `robots.txt が ${res.status} を返したため取得しません`);
    robotsCache.set(origin, rules);
    return rules;
  }

  return async (url) => {
    let target: URL;
    try {
      target = new URL(url);
    } catch {
      throw new CollectError('fetch', `URLが不正です: ${url}`);
    }
    const rules = await robotsFor(target.origin);
    if (!isPathAllowed(rules, target.pathname + target.search)) {
      throw new CollectError('robots', `robots.txt で禁止されているパスのため取得しません: ${target.pathname}`);
    }

    let res: Response;
    try {
      res = await get(url, userAgent, fetchImpl);
    } catch (err) {
      throw new CollectError('fetch', `取得に失敗しました: ${errorMessage(err)}`);
    }
    if (!res.ok) throw new CollectError('fetch', `HTTP ${res.status} が返りました`);
    if (Number(res.headers.get('content-length') ?? 0) > MAX_BODY_BYTES) throw new CollectError('fetch', 'ページが大きすぎます');
    const bytes = new Uint8Array(await res.arrayBuffer());
    if (bytes.length > MAX_BODY_BYTES) throw new CollectError('fetch', 'ページが大きすぎます');

    const contentType = res.headers.get('content-type') ?? '';
    return { url: res.url || url, contentType, body: decodeBody(bytes, contentType) };
  };
}
