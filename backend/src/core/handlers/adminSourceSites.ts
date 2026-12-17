import { SOURCE_FETCH_TYPES, SOURCE_PERMISSION_TYPES, SOURCE_PRIORITIES } from '../constants.js';
import type { Ctx } from '../context.js';
import { badRequest, notFound, ok, type ApiResponse } from '../http.js';
import { newId } from '../ids.js';
import { DEFAULT_PRIORITY, PRIORITY_INTERVAL_DAYS, priorityOf, suggestPriority } from '../sourcePriority.js';
import type { SitePagination, SourceSite } from '../types.js';
import { asObject, optString, rejectUnknownKeys, reqBoolean, reqOneOf, reqString, type JsonObject } from '../validation.js';

// 収集元サイトのCRUD。permissionType(許諾区分)は必須で、無許諾サイトは登録できない。
// priority(top=毎日 / high=4日 / standard=週1 / low=2週)は省略すると standard。

const SITE_FIELDS = ['name', 'url', 'fetchType', 'permissionType', 'permissionNote', 'enabled', 'priority', 'pagination'] as const;
const MAX_PAGES = 20;

/**
 * ページ送り。{ pattern: '…{n}…', maxPages: 2〜20 }。null で外す。
 * pattern は収集元と同じホストの http(s) で、{n}(ページ番号)を1つ含むこと。
 */
function parsePagination(v: unknown, url: string): SitePagination | null {
  if (v === null) return null;
  const o = asObject(v);
  rejectUnknownKeys(o, ['pattern', 'maxPages']);
  const pattern = reqString(o, 'pattern', 2000);
  const maxPages = o.maxPages;
  if (!Number.isInteger(maxPages) || (maxPages as number) < 2 || (maxPages as number) > MAX_PAGES) {
    throw badRequest(`pagination.maxPages は2〜${MAX_PAGES}の整数で指定してください`);
  }
  if (pattern.split('{n}').length !== 2) throw badRequest('pagination.pattern にはページ番号の {n} を1つ入れてください');
  try {
    const u = new URL(pattern.replace('{n}', '2'));
    if ((u.protocol !== 'https:' && u.protocol !== 'http:') || u.host !== new URL(url).host) throw new Error('host');
  } catch {
    throw badRequest('pagination.pattern は収集元と同じホストの http(s) の URL にしてください');
  }
  return { pattern, maxPages: maxPages as number };
}

function parseUrl(o: JsonObject): string {
  const url = reqString(o, 'url', 2000);
  try {
    const u = new URL(url);
    if (u.protocol !== 'https:' && u.protocol !== 'http:') throw new Error('scheme');
  } catch {
    throw badRequest('url は http(s) のURLで指定してください');
  }
  return url;
}

export async function list(c: Ctx): Promise<ApiResponse> {
  const sites = await c.deps.tables.sourceSites.scan();
  // priority は未設定なら standard。suggestedPriority は実績からの目安(自動では適用しない)。
  return ok(
    sites
      .sort((a, b) => a.createdAt.localeCompare(b.createdAt))
      .map((s) => ({
        ...s,
        priority: priorityOf(s),
        intervalDays: PRIORITY_INTERVAL_DAYS[priorityOf(s)],
        suggestedPriority: suggestPriority(s.stats),
      })),
  );
}

/** name / url / fetchType / permissionType が必須。enabled の既定は true。 */
export async function create(c: Ctx): Promise<ApiResponse> {
  const o = asObject(c.body);
  rejectUnknownKeys(o, SITE_FIELDS);
  const site: SourceSite = {
    siteId: newId('site'),
    name: reqString(o, 'name', 100),
    url: parseUrl(o),
    fetchType: reqOneOf(o.fetchType, SOURCE_FETCH_TYPES, 'fetchType'),
    permissionType: reqOneOf(o.permissionType, SOURCE_PERMISSION_TYPES, 'permissionType'),
    permissionNote: optString(o, 'permissionNote', 1000) ?? '',
    enabled: o.enabled === undefined ? true : reqBoolean(o, 'enabled'),
    priority: o.priority === undefined ? DEFAULT_PRIORITY : reqOneOf(o.priority, SOURCE_PRIORITIES, 'priority'),
    lastCollectedAt: null,
    lastResult: null,
    lastContentHash: null,
    createdAt: new Date().toISOString(),
  };
  const pagination = o.pagination === undefined ? null : parsePagination(o.pagination, site.url);
  if (pagination) site.pagination = pagination;
  await c.deps.tables.sourceSites.put(site);
  return ok(site, 201);
}

/** 指定した項目だけ更新する。url を変えたときは内容ハッシュを捨てて次回必ず再取得する。 */
export async function update(c: Ctx): Promise<ApiResponse> {
  const siteId = c.params.siteId as string;
  const current = await c.deps.tables.sourceSites.get(siteId);
  if (!current) throw notFound('収集元サイトが見つかりませんでした');

  const o = asObject(c.body);
  rejectUnknownKeys(o, SITE_FIELDS);
  const next: SourceSite = { ...current };
  if (o.name !== undefined) next.name = reqString(o, 'name', 100);
  if (o.url !== undefined) {
    next.url = parseUrl(o);
    if (next.url !== current.url) next.lastContentHash = null;
  }
  if (o.fetchType !== undefined) next.fetchType = reqOneOf(o.fetchType, SOURCE_FETCH_TYPES, 'fetchType');
  if (o.permissionType !== undefined) next.permissionType = reqOneOf(o.permissionType, SOURCE_PERMISSION_TYPES, 'permissionType');
  if (o.permissionNote !== undefined) next.permissionNote = optString(o, 'permissionNote', 1000) ?? '';
  if (o.enabled !== undefined) next.enabled = reqBoolean(o, 'enabled');
  if (o.priority !== undefined) next.priority = reqOneOf(o.priority, SOURCE_PRIORITIES, 'priority');
  if (o.pagination !== undefined) {
    const p = parsePagination(o.pagination, next.url);
    // ページの数や形が変わったら、2ページ目からの状態は捨てて読み直す。
    if (JSON.stringify(p) !== JSON.stringify(current.pagination ?? null)) delete next.pageState;
    if (p) next.pagination = p;
    else delete next.pagination;
  }
  await c.deps.tables.sourceSites.put(next);
  return ok(next);
}

export async function remove(c: Ctx): Promise<ApiResponse> {
  const siteId = c.params.siteId as string;
  if (!(await c.deps.tables.sourceSites.get(siteId))) throw notFound('収集元サイトが見つかりませんでした');
  await c.deps.tables.sourceSites.delete(siteId);
  return ok({ siteId, deleted: true });
}
