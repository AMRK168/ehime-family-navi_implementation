// data/source-sites.json の収集元サイトを登録する(同じURLは更新。何度実行しても重複しない)。
//
//   npm run register-sites -- --local              ローカルの .local-data に登録
//   npm run register-sites -- --api <ベースURL>     運営API経由で登録(ADMIN_API_KEY が必要。AWS用)
//   オプション: --dry-run(登録せず内容だけ表示)  --file <path>(既定 data/source-sites.json)
//
// 既存サイトの enabled(運営が止めたかどうか)と、収集の実績・内容ハッシュは上書きしない。
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { createLocalTables } from '../src/adapters/local/fileTable.js';
import { SOURCE_FETCH_TYPES, SOURCE_PERMISSION_TYPES, SOURCE_PRIORITIES } from '../src/core/constants.js';
import type { FetchType, PermissionType, SitePagination, SourcePriority, SourceSite } from '../src/core/types.js';

interface Entry {
  name: string;
  url: string;
  fetchType: FetchType;
  permissionType: PermissionType;
  permissionNote: string;
  priority: SourcePriority;
  enabled: boolean;
  /** ページ送り(任意)。 */
  pagination?: SitePagination;
}

function arg(name: string): string | undefined {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}
const has = (name: string) => process.argv.includes(name);

function loadEntries(file: string): Entry[] {
  const raw = JSON.parse(readFileSync(file, 'utf8')) as {
    defaults?: Partial<Entry>;
    sites?: (Partial<Entry> & { note?: string })[];
  };
  const defaults = raw.defaults ?? {};
  const seen = new Set<string>();
  return (raw.sites ?? []).map((s, i) => {
    const note = [defaults.permissionNote, s.note].filter(Boolean).join(' / ');
    const e: Entry = {
      name: String(s.name ?? ''),
      url: String(s.url ?? ''),
      fetchType: (s.fetchType ?? defaults.fetchType) as FetchType,
      permissionType: (s.permissionType ?? defaults.permissionType) as PermissionType,
      permissionNote: (s.permissionNote ?? note).slice(0, 1000),
      priority: (s.priority ?? defaults.priority ?? 'standard') as SourcePriority,
      enabled: s.enabled ?? defaults.enabled ?? true,
      ...(s.pagination ? { pagination: s.pagination } : {}),
    };
    const where = `sites[${i}] (${e.name || e.url})`;
    if (!e.name || !/^https?:\/\//.test(e.url)) throw new Error(`${where}: name と http(s) の url が必要です`);
    if (!(SOURCE_FETCH_TYPES as readonly string[]).includes(e.fetchType)) throw new Error(`${where}: fetchType が不正です`);
    if (!(SOURCE_PERMISSION_TYPES as readonly string[]).includes(e.permissionType)) {
      throw new Error(`${where}: permissionType が必須です(無許諾のサイトは登録できません)`);
    }
    if (!(SOURCE_PRIORITIES as readonly string[]).includes(e.priority)) throw new Error(`${where}: priority が不正です`);
    if (seen.has(e.url)) throw new Error(`${where}: url が重複しています`);
    seen.add(e.url);
    return e;
  });
}

const siteIdOf = (url: string) => `site_${createHash('sha1').update(url).digest('hex').slice(0, 12)}`;

async function registerLocal(entries: Entry[], dryRun: boolean): Promise<void> {
  const tables = createLocalTables(resolve(process.env.LOCAL_DATA_DIR || '.local-data'));
  const existing = new Map((await tables.sourceSites.scan()).map((s) => [s.url, s]));
  for (const e of entries) {
    const current = existing.get(e.url);
    const site: SourceSite = {
      ...(current ?? {
        siteId: siteIdOf(e.url), enabled: e.enabled, lastCollectedAt: null, lastResult: null, lastContentHash: null,
        createdAt: new Date().toISOString(),
      }),
      name: e.name, url: e.url, fetchType: e.fetchType, permissionType: e.permissionType,
      permissionNote: e.permissionNote, priority: e.priority,
      ...(e.pagination ? { pagination: e.pagination } : {}),
    };
    console.log(`${current ? '更新' : '追加'}  [${e.priority.padEnd(8)}] ${e.name}  ${e.url}`);
    if (!dryRun) await tables.sourceSites.put(site);
  }
}

async function registerApi(entries: Entry[], base: string, dryRun: boolean): Promise<void> {
  const key = process.env.ADMIN_API_KEY;
  if (!key) throw new Error('ADMIN_API_KEY が未設定です(運営APIのキー)');
  const call = async (method: string, path: string, body?: unknown): Promise<unknown> => {
    const res = await fetch(base.replace(/\/+$/, '') + path, {
      method,
      headers: { 'content-type': 'application/json', 'x-admin-key': key },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    if (!res.ok) throw new Error(`${method} ${path} → HTTP ${res.status}: ${text.slice(0, 200)}`);
    return (JSON.parse(text) as { data: unknown }).data;
  };
  const existing = new Map(((await call('GET', '/admin/source-sites')) as SourceSite[]).map((s) => [s.url, s]));
  for (const e of entries) {
    const current = existing.get(e.url);
    console.log(`${current ? '更新' : '追加'}  [${e.priority.padEnd(8)}] ${e.name}  ${e.url}`);
    if (dryRun) continue;
    const { url, enabled, ...rest } = e;
    if (current) await call('PUT', `/admin/source-sites/${current.siteId}`, rest);
    else await call('POST', '/admin/source-sites', { ...rest, url, enabled });
  }
}

const entries = loadEntries(resolve(arg('--file') ?? 'data/source-sites.json'));
const dryRun = has('--dry-run');
const api = arg('--api');
if (api) await registerApi(entries, api, dryRun);
else if (has('--local')) await registerLocal(entries, dryRun);
else {
  console.error('--local か --api <ベースURL> を指定してください(使い方はファイル冒頭のコメント)');
  process.exit(2);
}
console.log(`${dryRun ? '[dry-run] ' : ''}${entries.length} 件を処理しました`);
