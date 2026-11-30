// 優先度スケジュールの見通しを表示する(通信なし。登録も実行もしない)。
//   npm run plan-schedule [-- --days 28] [--budget 18] [--file data/source-sites.json]
//
// 「全サイトの収集が毎回成功し、毎回ページが変わっていて AI を1回ずつ呼ぶ」最悪ケースの想定。
// 実際は内容が変わらなければ AI を呼ばないので、これ以下に収まる。
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { addDays } from '../src/core/dates.js';
import { PRIORITY_INTERVAL_DAYS, selectDue } from '../src/core/sourcePriority.js';
import type { SourcePriority, SourceSite } from '../src/core/types.js';

function arg(name: string, fallback: string): string {
  const i = process.argv.indexOf(name);
  return i >= 0 ? (process.argv[i + 1] ?? fallback) : fallback;
}
const days = Number(arg('--days', '28'));
const budget = Number(arg('--budget', '18'));
const raw = JSON.parse(readFileSync(resolve(arg('--file', 'data/source-sites.json')), 'utf8')) as {
  sites: { name: string; url: string; priority?: SourcePriority }[];
};

let sites: SourceSite[] = raw.sites.map((s, i) => ({
  siteId: `s${i}`, name: s.name, url: s.url, fetchType: 'html', permissionType: 'public', permissionNote: '', enabled: true,
  priority: s.priority ?? 'standard', lastCollectedAt: null, lastResult: null, lastContentHash: null,
  createdAt: `2026-11-01T00:00:${String(i).padStart(2, '0')}Z`,
}));

const tiers = (['top', 'high', 'standard', 'low'] as const).map((p) => ({ p, n: sites.filter((s) => s.priority === p).length }));
console.log(`登録 ${sites.length} 件 / 1日の呼び出し上限 ${budget} 回`);
for (const t of tiers) console.log(`  ${t.p.padEnd(8)} ${PRIORITY_INTERVAL_DAYS[t.p]}日に1回  ${t.n} 件`);

const start = '2026-11-11'; // 登録直後の初回(全サイトが未収集)から数える
let peak = 0;
let total = 0;
console.log('\n日付        呼び出し  処理したサイト');
for (let d = 0; d < days; d++) {
  const today = addDays(start, d);
  const { due } = selectDue(sites, today);
  const run = due.slice(0, budget);
  const deferred = due.length - run.length;
  total += run.length;
  peak = Math.max(peak, run.length);
  const done = new Set(run.map((s) => s.siteId));
  sites = sites.map((s) => (done.has(s.siteId) ? { ...s, lastCollectedAt: `${today}T03:00:00Z` } : s));
  const names = run.map((s) => s.name.replace(/ .*/, '')).join('・');
  console.log(`${today}  ${String(run.length).padStart(3)}${deferred ? ` (+${deferred}件は翌日へ)` : ''}      ${names}`);
}
console.log(`\n${days}日間の合計 ${total} 回 / 1日平均 ${(total / days).toFixed(1)} 回 / 最大 ${peak} 回`);
