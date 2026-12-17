// 優先度スケジュールの見通しを表示する(通信なし。登録も実行もしない)。
//   npm run plan-schedule [-- --days 28] [--budget 18] [--file data/source-sites.json] [--with data/source-sites-candidates.json]
//   --with: 候補のファイルも足して、有効にしたときの見通しを出す(候補は enabled=false でも数える)
//
// 「全ページの収集が毎回成功し、毎回ページが変わっていて AI を1回ずつ呼ぶ」最悪ケースの想定。
// 実際は内容が変わらなければ AI を呼ばないので、これ以下に収まる。
// ページ送りのあるサイトは、ページごとに間隔を空ける(sourcePriority.ts の pageIntervalDays)。
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { addDays } from '../src/core/dates.js';
import { expandPages, pageIntervalDays, selectDue } from '../src/core/sourcePriority.js';
import type { PageState, SitePagination, SourcePriority, SourceSite } from '../src/core/types.js';

function arg(name: string): string | undefined {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}
const days = Number(arg('--days') ?? '28');
const budget = Number(arg('--budget') ?? '18');
type Raw = { defaults?: { enabled?: boolean }; sites: { name: string; url: string; priority?: SourcePriority; enabled?: boolean; pagination?: SitePagination }[] };
const load = (file: string, includeDisabled: boolean) => {
  const raw = JSON.parse(readFileSync(resolve(file), 'utf8')) as Raw;
  return raw.sites.filter((s) => includeDisabled || (s.enabled ?? raw.defaults?.enabled ?? true));
};
const entries = [...load(arg('--file') ?? 'data/source-sites.json', false), ...(arg('--with') ? load(arg('--with')!, true) : [])];
let sites: SourceSite[] = entries.map((s, i) => ({
  siteId: `s${i}`, name: s.name, url: s.url, fetchType: 'html', permissionType: 'public', permissionNote: '', enabled: true,
  priority: s.priority ?? 'standard', lastCollectedAt: null, lastResult: null, lastContentHash: null,
  createdAt: `2026-11-01T00:00:${String(i).padStart(2, '0')}Z`, ...(s.pagination ? { pagination: s.pagination } : {}),
}));
const units = expandPages(sites);
const perDay = units.reduce((a, u) => a + 1 / pageIntervalDays(u, u.page ?? 1), 0);
console.log(`有効なサイト ${sites.length} 件(ページ ${units.length} 個) / 1日の呼び出し上限 ${budget} 回 / 平均の必要回数 ${perDay.toFixed(1)} 回/日`);

const start = '2026-11-11'; // 全ページが未収集の初回から数える
let peak = 0;
let total = 0;
let deferredTotal = 0;
console.log('\n日付        呼び出し  延期');
for (let d = 0; d < days; d++) {
  const today = addDays(start, d);
  const { due } = selectDue(expandPages(sites), today);
  const run = due.slice(0, budget);
  const deferred = due.length - run.length;
  total += run.length;
  deferredTotal += deferred;
  peak = Math.max(peak, run.length);
  const at = `${today}T03:00:00Z`;
  for (const u of run) {
    sites = sites.map((s) => {
      if (s.siteId !== u.siteId) return s;
      if ((u.page ?? 1) <= 1) return { ...s, lastCollectedAt: at };
      const st: PageState = { lastCollectedAt: at, lastContentHash: null, lastResult: null };
      return { ...s, pageState: { ...s.pageState, [String(u.page)]: st } };
    });
  }
  console.log(`${today}  ${String(run.length).padStart(3)}     ${deferred ? `${deferred}ページは翌日へ` : ''}`);
}
console.log(`\n${days}日間の合計 ${total} 回 / 1日平均 ${(total / days).toFixed(1)} 回 / 最大 ${peak} 回 / 延期のべ ${deferredTotal} ページ`);
