import { createHash, timingSafeEqual } from 'node:crypto';
import { ADMIN_KEY_HEADER } from './constants.js';
import type { AuthedCtx, Ctx, Deps } from './context.js';
import * as adminSites from './handlers/adminSourceSites.js';
import * as admin from './handlers/admin.js';
import * as attributes from './handlers/attributes.js';
import * as auth from './handlers/auth.js';
import * as events from './handlers/events.js';
import * as adminBusinesses from './handlers/adminBusinesses.js';
import * as adminDashboard from './handlers/adminDashboard.js';
import * as business from './handlers/business.js';
import * as listingRequests from './handlers/listingRequests.js';
import * as adminThreads from './handlers/adminThreads.js';
import * as threads from './handlers/threads.js';
import * as logs from './handlers/logs.js';
import * as myListings from './handlers/myListings.js';
import * as recommend from './handlers/recommend.js';
import * as reservations from './handlers/reservations.js';
import * as sharePage from './handlers/sharePage.js';
import * as submissions from './handlers/submissions.js';
import * as uploads from './handlers/uploads.js';
import * as visits from './handlers/visits.js';
import {
  ApiError, badRequest, fail, forbidden, notFound, unauthorized,
  type ApiRequest, type ApiResponse,
} from './http.js';
import { newId } from './ids.js';

type Handler<C> = (c: C) => Promise<ApiResponse>;
type Route =
  | { method: string; path: string; auth: 'user'; handler: Handler<AuthedCtx> }
  | { method: string; path: string; auth: 'none' | 'admin'; handler: Handler<Ctx> };

// /events/recommend は /events/:eventId より先に置く。
const ROUTES: Route[] = [
  { method: 'POST', path: '/auth/guest', auth: 'none', handler: auth.guest },
  { method: 'POST', path: '/auth/refresh', auth: 'none', handler: auth.refresh },
  // 共有リンク(LINE などのプレビュー用 HTML)。ゲスト認証なしで読める。公開済みのイベントだけ。
  { method: 'GET', path: '/e/:eventId', auth: 'none', handler: sharePage.page },

  { method: 'GET', path: '/events', auth: 'user', handler: events.list },
  { method: 'GET', path: '/events/recommend', auth: 'user', handler: recommend.recommend },
  { method: 'GET', path: '/events/:eventId', auth: 'user', handler: events.detail },

  { method: 'GET', path: '/reservations', auth: 'user', handler: reservations.list },
  { method: 'POST', path: '/reservations', auth: 'user', handler: reservations.create },
  { method: 'DELETE', path: '/reservations/:reservationId', auth: 'user', handler: reservations.cancel },

  { method: 'GET', path: '/visits', auth: 'user', handler: visits.list },
  { method: 'POST', path: '/visits', auth: 'user', handler: visits.create },
  { method: 'DELETE', path: '/visits/:visitId', auth: 'user', handler: visits.remove },

  { method: 'POST', path: '/submissions', auth: 'user', handler: submissions.create },
  // 事業者(business_listing_spec_v2.md)。権限はゲスト ID で判定する。/my-listings/requests は /:eventId より先に置く。
  { method: 'GET', path: '/me/business', auth: 'user', handler: business.me },
  { method: 'POST', path: '/business-links/redeem', auth: 'user', handler: business.redeem },
  // 運営とのやりとり(operator_console_spec_v2.md)。申請したゲスト・承認時の事業者のメンバーだけが見られる。
  { method: 'GET', path: '/me/threads', auth: 'user', handler: threads.list },
  { method: 'GET', path: '/threads/:threadId/messages', auth: 'user', handler: threads.messages },
  { method: 'POST', path: '/threads/:threadId/messages', auth: 'user', handler: threads.post },
  { method: 'GET', path: '/my-listings', auth: 'user', handler: myListings.list },
  { method: 'GET', path: '/my-listings/requests', auth: 'user', handler: listingRequests.list },
  { method: 'PUT', path: '/my-listings/:eventId/schedule', auth: 'user', handler: myListings.updateSchedule },
  { method: 'POST', path: '/my-listings/:eventId/withdraw', auth: 'user', handler: myListings.withdraw },
  { method: 'POST', path: '/my-listings/:eventId/requests', auth: 'user', handler: listingRequests.create },

  { method: 'POST', path: '/uploads/presign', auth: 'user', handler: uploads.presign },
  { method: 'PUT', path: '/attributes', auth: 'user', handler: attributes.put },
  { method: 'POST', path: '/logs', auth: 'user', handler: logs.post },

  { method: 'GET', path: '/admin/submissions', auth: 'admin', handler: admin.listSubmissions },
  { method: 'POST', path: '/admin/submissions/:id/approve', auth: 'admin', handler: admin.approve },
  { method: 'POST', path: '/admin/submissions/:id/reject', auth: 'admin', handler: adminThreads.rejectSubmission },
  { method: 'GET', path: '/admin/threads', auth: 'admin', handler: adminThreads.list },
  { method: 'GET', path: '/admin/threads/:threadId/messages', auth: 'admin', handler: adminThreads.messages },
  { method: 'POST', path: '/admin/threads/:threadId/messages', auth: 'admin', handler: adminThreads.post },
  { method: 'GET', path: '/admin/collection-runs', auth: 'admin', handler: adminThreads.collectionRuns },
  { method: 'GET', path: '/admin/businesses', auth: 'admin', handler: adminBusinesses.listBusinesses },
  { method: 'POST', path: '/admin/businesses/:id/link-codes', auth: 'admin', handler: adminBusinesses.issueLinkCode },
  { method: 'DELETE', path: '/admin/businesses/:id/members/:userId', auth: 'admin', handler: adminBusinesses.removeMember },
  // 停止(旧パス /revoke も同じ処理)と再開。
  { method: 'POST', path: '/admin/businesses/:id/revoke', auth: 'admin', handler: adminBusinesses.suspendBusiness },
  { method: 'POST', path: '/admin/businesses/:id/suspend', auth: 'admin', handler: adminBusinesses.suspendBusiness },
  { method: 'POST', path: '/admin/businesses/:id/reactivate', auth: 'admin', handler: adminBusinesses.reactivateBusiness },
  { method: 'GET', path: '/admin/dashboard', auth: 'admin', handler: adminDashboard.dashboard },
  { method: 'GET', path: '/admin/guests', auth: 'admin', handler: adminDashboard.guests },
  { method: 'GET', path: '/admin/requests', auth: 'admin', handler: adminBusinesses.listRequests },
  { method: 'POST', path: '/admin/requests/:id/approve', auth: 'admin', handler: adminBusinesses.approveRequest },
  { method: 'POST', path: '/admin/requests/:id/reject', auth: 'admin', handler: adminBusinesses.rejectRequest },
  { method: 'GET', path: '/admin/source-sites', auth: 'admin', handler: adminSites.list },
  { method: 'POST', path: '/admin/source-sites', auth: 'admin', handler: adminSites.create },
  { method: 'PUT', path: '/admin/source-sites/:siteId', auth: 'admin', handler: adminSites.update },
  { method: 'DELETE', path: '/admin/source-sites/:siteId', auth: 'admin', handler: adminSites.remove },
];

function matchPath(pattern: string, path: string): Record<string, string> | null {
  const p = pattern.split('/').filter(Boolean);
  const a = path.split('/').filter(Boolean);
  if (p.length !== a.length) return null;
  const params: Record<string, string> = {};
  for (let i = 0; i < p.length; i++) {
    const seg = p[i] as string;
    const actual = a[i] as string;
    if (seg.startsWith(':')) {
      try {
        params[seg.slice(1)] = decodeURIComponent(actual);
      } catch {
        return null;
      }
    } else if (seg !== actual) {
      return null;
    }
  }
  return params;
}

function sha256(s: string): Buffer {
  return createHash('sha256').update(s).digest();
}

/** ADMIN_API_KEY 未設定なら全拒否。長さの違いを漏らさないよう、ハッシュ同士を定数時間で比較する。 */
function assertAdmin(req: ApiRequest, deps: Deps): void {
  const expected = deps.config.adminApiKey;
  const given = req.headers[ADMIN_KEY_HEADER];
  if (!expected || !given || !timingSafeEqual(sha256(expected), sha256(given))) {
    throw forbidden('運営用キーが無効です');
  }
}

function parseBody(raw: string | undefined): unknown {
  if (raw === undefined || raw.trim() === '') return undefined;
  try {
    return JSON.parse(raw);
  } catch {
    throw badRequest('リクエストボディのJSONが不正です');
  }
}

async function dispatch(req: ApiRequest, deps: Deps): Promise<ApiResponse> {
  for (const route of ROUTES) {
    if (route.method !== req.method) continue;
    const params = matchPath(route.path, req.path);
    if (!params) continue;

    if (route.auth === 'admin') assertAdmin(req, deps);
    if (route.auth === 'user' && !req.userId) throw unauthorized();

    const ctx: Ctx = { req, deps, params, query: req.query, body: parseBody(req.body), userId: req.userId };
    return route.auth === 'user' ? route.handler({ ...ctx, userId: req.userId as string }) : route.handler(ctx);
  }
  throw notFound('このAPIは存在しません');
}

/** 実行環境に依存しない入口。ローカルサーバーも Lambda もこれを呼ぶ。 */
export async function handle(req: ApiRequest, deps: Deps): Promise<ApiResponse> {
  const requestId = req.requestId ?? newId('req');
  let res: ApiResponse;
  try {
    res = await dispatch(req, deps);
  } catch (err) {
    if (err instanceof ApiError) {
      res = fail(err.code, err.status, err.message);
    } else {
      console.error(`[${requestId}] unhandled error:`, err);
      res = fail('INTERNAL_ERROR', 500, '通信に失敗しました。時間をおいてもう一度お試しください');
    }
  }
  if (res.status >= 400 || res.html !== undefined) return res;
  return { status: res.status, body: { ...(res.body as Record<string, unknown>), meta: { requestId } } };
}
