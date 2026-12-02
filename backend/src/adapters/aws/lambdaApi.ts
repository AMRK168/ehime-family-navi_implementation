import type { Deps } from '../../core/context.js';
import type { ApiRequest } from '../../core/http.js';
import { handle } from '../../core/router.js';

/** API Gateway HTTP API (payload format 2.0) のうち使う部分だけの型。 */
export interface HttpApiEvent {
  rawPath: string;
  rawQueryString?: string;
  queryStringParameters?: Record<string, string>;
  headers?: Record<string, string>;
  body?: string;
  isBase64Encoded?: boolean;
  requestContext: {
    requestId?: string;
    stage?: string;
    http: { method: string };
    authorizer?: { jwt?: { claims?: Record<string, unknown> } };
  };
}

export interface HttpApiResult {
  statusCode: number;
  headers: Record<string, string>;
  body: string;
}

/** `/prod/events` → `/events`。STAGE_PREFIX、無ければ requestContext.stage($default 以外)の接頭辞を除く。 */
export function stripStage(rawPath: string, stagePrefix: string, stage: string | undefined): string {
  const candidates = [stagePrefix, stage && stage !== '$default' ? stage : ''].filter(Boolean);
  for (const prefix of candidates) {
    const head = `/${prefix}`;
    if (rawPath === head) return '/';
    if (rawPath.startsWith(`${head}/`)) return rawPath.slice(head.length);
  }
  return rawPath;
}

export function toApiRequest(event: HttpApiEvent, stagePrefix: string): ApiRequest {
  const headers: Record<string, string> = {};
  for (const [k, v] of Object.entries(event.headers ?? {})) headers[k.toLowerCase()] = v;
  const sub = event.requestContext.authorizer?.jwt?.claims?.sub;
  const body = event.body && event.isBase64Encoded ? Buffer.from(event.body, 'base64').toString('utf8') : event.body;
  return {
    method: event.requestContext.http.method.toUpperCase(),
    path: stripStage(event.rawPath, stagePrefix, event.requestContext.stage),
    query: event.queryStringParameters ?? {},
    headers,
    body,
    userId: typeof sub === 'string' && sub ? sub : undefined,
    requestId: event.requestContext.requestId,
  };
}

export function createLambdaHandler(deps: Deps): (event: HttpApiEvent) => Promise<HttpApiResult> {
  return async (event) => {
    // ブラウザの CORS プリフライト。ANY ルートが OPTIONS も受けるため、ここで 204 を返す(CORS ヘッダは API Gateway が付ける)。
    if (event.requestContext.http.method.toUpperCase() === 'OPTIONS') {
      const preflight: HttpApiResult = { statusCode: 204, headers: {}, body: '' };
      return preflight;
    }
    const res = await handle(toApiRequest(event, deps.config.stagePrefix), deps);
    if (res.html !== undefined) {
      // 共有リンクのプレビュー用ページ。CloudFront が短時間キャッシュする。
      return {
        statusCode: res.status,
        headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'public, max-age=300' },
        body: res.html,
      };
    }
    return {
      statusCode: res.status,
      headers: { 'content-type': 'application/json; charset=utf-8' },
      body: JSON.stringify(res.body),
    };
  };
}
