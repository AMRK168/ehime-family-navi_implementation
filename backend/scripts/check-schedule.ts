// 収集の「優先度スケジュール」と「上限対応」を、外部通信なしで確認する。
//   npm run check-schedule
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createLocalTables } from '../src/adapters/local/fileTable.js';
import { runCollection } from '../src/collector/collect.js';
import { CollectError, QuotaExceededError } from '../src/collector/errors.js';
import { GeminiClient, parseQuotaError } from '../src/collector/gemini.js';
import type { CollectServices } from '../src/collector/services.js';
import { validateExtracted } from '../src/collector/validate.js';
import { addToStats, isDue, selectDue, suggestPriority } from '../src/core/sourcePriority.js';
import type { SourcePriority, SourceSite } from '../src/core/types.js';

const TODAY = '2026-11-09';
let failed = 0;
async function check(name: string, fn: () => void | Promise<void>): Promise<void> {
  try {
    await fn();
    console.log(`PASS  ${name}`);
  } catch (err) {
    failed++;
    console.log(`FAIL  ${name}\n      ${err instanceof Error ? err.message : String(err)}`);
  }
}

const site = (id: string, over: Partial<SourceSite> = {}): SourceSite => ({
  siteId: id, name: id, url: `https://example.com/${id}`, fetchType: 'html', permissionType: 'public', permissionNote: '',
  enabled: true, lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: `2026-11-01T00:00:0${id.length % 10}Z`, ...over,
});
const at = (day: string) => `${day}T03:00:00Z`; // JST 12:00

// ---------- Gemini: 429 は再試行しない / 間隔 / 呼び出し上限 ----------
// 実際に受け取った無料枠超過のレスポンス(2026-11-10)と同じ形。
const DAILY_429 = JSON.stringify({
  error: {
    code: 429, status: 'RESOURCE_EXHAUSTED',
    message: 'Generate content requests per day limit exceeded on Free Tier.',
    details: [
      { '@type': 'type.googleapis.com/google.rpc.QuotaFailure', violations: [{ quotaId: 'GenerateRequestsPerDayPerProjectPerModel-FreeTier', quotaValue: '20' }] },
      { '@type': 'type.googleapis.com/google.rpc.RetryInfo', retryDelay: '22462s' },
    ],
  },
});
const MINUTE_429 = JSON.stringify({
  error: { code: 429, status: 'RESOURCE_EXHAUSTED', details: [{ violations: [{ quotaId: 'GenerateRequestsPerMinutePerProjectPerModel-FreeTier' }] }, { retryDelay: '31s' }] },
});
const okBody = JSON.stringify({ candidates: [{ content: { parts: [{ text: JSON.stringify({ events: [] }) }] }, finishReason: 'STOP' }] });

function client(responses: { status: number; body: string }[], extra: { minIntervalMs?: number; callLimit?: number } = {}) {
  const sleeps: number[] = [];
  let now = 1_000_000;
  let i = 0;
  const c = new GeminiClient({
    apiKey: 'k', model: 'm', minIntervalMs: extra.minIntervalMs ?? 0, callLimit: extra.callLimit,
    nowMs: () => now,
    sleep: async (ms) => { sleeps.push(ms); now += ms; },
    fetchImpl: (async () => {
      const r = responses[Math.min(i++, responses.length - 1)] as { status: number; body: string };
      return new Response(r.body, { status: r.status });
    }) as unknown as typeof fetch,
  });
  return { c, sleeps };
}
const ctx = { today: TODAY, siteName: 's' };

await check('Gemini: 日次上限(PerDay)の 429 は再試行せず、1回で QuotaExceededError(daily)', async () => {
  const { c, sleeps } = client([{ status: 429, body: DAILY_429 }]);
  const err = await c.extractEvents('t', ctx).catch((e: unknown) => e);
  assert.ok(err instanceof QuotaExceededError);
  assert.equal(err.scope, 'daily');
  assert.equal(err.blocksRun, true);
  assert.equal(err.retryAfterSec, 22462);
  assert.equal(c.calls, 1, '429 を再試行してしまった');
  assert.deepEqual(sleeps, [], '429 のあとにバックオフ待機してしまった');
  assert.ok(err.message.includes('1日あたりの上限'));
});
await check('Gemini: 短時間の上限(PerMinute)の 429 は rate(実行は止めない)', async () => {
  const { c } = client([{ status: 429, body: MINUTE_429 }]);
  const err = await c.extractEvents('t', ctx).catch((e: unknown) => e);
  assert.ok(err instanceof QuotaExceededError && err.scope === 'rate' && !err.blocksRun && err.retryAfterSec === 31);
  assert.equal(c.calls, 1);
  assert.equal(parseQuotaError('not json but says per day limit').scope, 'daily');
});
await check('Gemini: 呼び出し間隔(minIntervalMs)を空ける。1回目は待たず、2回目以降は不足分だけ待つ', async () => {
  const { c, sleeps } = client([{ status: 200, body: okBody }], { minIntervalMs: 3000 });
  await c.extractEvents('t', ctx);
  assert.deepEqual(sleeps, []);
  await c.extractEvents('t', ctx);
  await c.extractEvents('t', ctx);
  assert.deepEqual(sleeps, [3000, 3000]);
});
await check('Gemini: 呼び出し上限に達したら通信せず QuotaExceededError(budget)', async () => {
  const { c } = client([{ status: 200, body: okBody }], { callLimit: 2 });
  await c.extractEvents('t', ctx);
  await c.extractEvents('t', ctx);
  const err = await c.extractEvents('t', ctx).catch((e: unknown) => e);
  assert.ok(err instanceof QuotaExceededError && err.scope === 'budget' && err.blocksRun);
  assert.equal(c.calls, 2, '上限を超えて通信した');
  c.callLimit = 0;
  assert.equal(((await c.extractEvents('t', ctx).catch((e: unknown) => e)) as QuotaExceededError).scope, 'budget');
});

// ---------- 優先度スケジュール ----------
await check('収集間隔: top=毎日 / high=4日 / standard(既定)=7日 / low=14日、未収集は必ず対象', () => {
  const due = (p: SourcePriority | undefined, last: string | null) => isDue({ priority: p, lastCollectedAt: last }, TODAY);
  assert.equal(due('top', at('2026-11-08')), true);
  assert.equal(due('top', at('2026-11-09')), false, '同じ日に2回収集してしまう');
  assert.equal(due('high', at('2026-11-06')), false);
  assert.equal(due('high', at('2026-11-05')), true);
  assert.equal(due(undefined, at('2026-11-03')), false);
  assert.equal(due(undefined, at('2026-11-02')), true, '優先度未設定は standard(7日)');
  assert.equal(due('low', at('2026-10-27')), false);
  assert.equal(due('low', at('2026-10-26')), true);
  assert.equal(due('low', null), true);
});
await check('日付はJSTで数える(UTC 15:00 以降は翌日扱い)', () => {
  // 2026-11-08T16:00Z = JST 11/09 01:00 → 同日なので top は対象外
  assert.equal(isDue({ priority: 'top', lastCollectedAt: '2026-11-08T16:00:00Z' }, TODAY), false);
  assert.equal(isDue({ priority: 'top', lastCollectedAt: '2026-11-08T14:59:00Z' }, TODAY), true);
});
await check('処理順: 優先度 → 遅れ日数 → 登録順。未収集は最優先で先頭付近', () => {
  const sites = [
    site('low1', { priority: 'low' }),
    site('std1', { priority: 'standard', lastCollectedAt: at('2026-10-20') }),
    site('top1', { priority: 'top', lastCollectedAt: at('2026-11-08') }),
    site('top2', { priority: 'top', lastCollectedAt: at('2026-11-05') }),
    site('high1', { priority: 'high', lastCollectedAt: at('2026-11-01') }),
    site('notdue', { priority: 'high', lastCollectedAt: at('2026-11-08') }),
    site('top3', { priority: 'top', lastCollectedAt: null }),
  ];
  const { due, notDue } = selectDue(sites, TODAY);
  assert.deepEqual(due.map((s) => s.siteId), ['top3', 'top2', 'top1', 'high1', 'std1', 'low1']);
  assert.deepEqual(notDue.map((s) => s.siteId), ['notdue']);
});
await check('実績の集計と推奨優先度(3回未満は判断しない)', () => {
  let s = addToStats(undefined, true, 5);
  s = addToStats(s, false, 0);
  assert.deepEqual(s, { runs: 2, changedRuns: 1, eventsSeen: 5 });
  assert.equal(suggestPriority(s), null);
  const stats = (runs: number, changedRuns: number, eventsSeen: number) => ({ runs, changedRuns, eventsSeen });
  assert.equal(suggestPriority(stats(10, 8, 40)), 'top');
  assert.equal(suggestPriority(stats(10, 3, 6)), 'high');
  assert.equal(suggestPriority(stats(10, 1, 2)), 'standard');
  assert.equal(suggestPriority(stats(10, 0, 0)), 'low');
  assert.equal(suggestPriority(undefined), null);
});

// ---------- 健診などの行政サービスを除外 ----------
await check('除外: 健診・検診・予防接種などのタイトルは admin_service。親子の交流・体験は残す', () => {
  const base = { isEvent: true, eventType: 'other', startDate: '2026-11-18', endDate: '2026-11-18', locationName: '保健センター', description: '案内', confidence: 0.9 };
  const reason = (title: string) => { const r = validateExtracted({ ...base, title }, TODAY); return r.ok ? 'ok' : r.reason; };
  for (const t of ['５歳児健診', '秋の特定健診・がん検診', 'インフルエンザ予防接種', '乳幼児健康診査', '令和７年度決算審査特別委員会日程', '高卒採用を検討する企業向けのオンラインセミナー', '工事の入札説明会', '思春期の個別相談']) assert.equal(reason(t), 'admin_service', t);
  for (const t of ['まめちびクラブ', '親子で作るクリスマスリース', '子育てサロン', '秋の収穫体験', '子ども議会', '【予約制】離乳食講座']) assert.equal(reason(t), 'ok', t);
});

// ---------- 収集フロー(上限・延期) ----------
interface Harness {
  services: CollectServices;
  fetched: string[];
  extractCalls: () => number;
  limit: () => number | null;
  clock: { value: Date };
}
function harness(extract: (n: number) => Promise<unknown[]>, over: Partial<CollectServices> = {}): Harness {
  const clock = { value: new Date(at(TODAY)) };
  const fetched: string[] = [];
  let n = 0;
  let limit: number | null = null;
  const services: CollectServices = {
    fetchPage: async (url) => { fetched.push(url); return { url, contentType: 'text/html', body: `<p>本文 ${url}</p>` }; },
    extract: async () => extract(n++),
    geocode: async () => null,
    geminiCalls: () => n,
    now: () => clock.value,
    dailyBudget: 18,
    setCallLimit: (l) => { limit = l; },
    maxRunMs: 60 * 60 * 1000,
    ...over,
  };
  return { services, fetched, extractCalls: () => n, limit: () => limit, clock };
}
async function withTables<T>(fn: (t: ReturnType<typeof createLocalTables>) => Promise<T>): Promise<T> {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-sched-'));
  try { return await fn(createLocalTables(dir)); } finally { await rm(dir, { recursive: true, force: true }); }
}
const quota = (scope: 'daily' | 'budget' | 'rate') => new QuotaExceededError(scope, `テスト用の上限(${scope})`);

await check('日次上限: そのサイトを延期(失敗にしない)し、残りは取得せず延期。再試行なし・lastCollectedAt は据え置き', () =>
  withTables(async (tables) => {
    for (const id of ['a1', 'b22', 'c333']) await tables.sourceSites.put(site(id, { priority: 'top' }));
    await tables.sourceSites.put(site('done', { priority: 'top', lastCollectedAt: at(TODAY) }));
    const h = harness(async () => { throw quota('daily'); });
    const run = await runCollection(tables, h.services);

    assert.equal(h.extractCalls(), 1, '上限のあとも Gemini を呼んだ');
    assert.equal(h.fetched.length, 1, '上限のあとに残りのサイトを取得した');
    assert.deepEqual([run.sitesFailed, run.sitesSucceeded, run.sitesProcessed], [0, 0, 0]);
    assert.equal(run.sitesDeferred, 3);
    assert.deepEqual(run.deferred?.map((d) => d.siteId), ['a1', 'b22', 'c333']);
    assert.ok(run.deferred?.[0]?.reason.includes('daily'), '延期の理由に上限の種類が残っていない');
    assert.ok(run.deferred?.[1]?.reason.includes('前のサイトで上限に達した'));
    assert.ok(run.stoppedReason?.includes('上限'));
    assert.equal(run.sitesNotDue, 1);
    for (const id of ['a1', 'b22', 'c333']) {
      const s = await tables.sourceSites.get(id);
      assert.equal(s?.lastResult?.status, 'deferred', `${id} が延期として記録されていない`);
      assert.equal(s?.lastCollectedAt, null, `${id} の lastCollectedAt を更新してしまった`);
    }
    assert.equal((await tables.collectionRuns.scan())[0]?.sitesDeferred, 3);
  }));

await check('翌日: 延期したサイトが遅れた分だけ先に処理され、実績(stats)と lastCollectedAt が付く', () =>
  withTables(async (tables) => {
    await tables.sourceSites.put(site('a1', { priority: 'top', lastResult: { status: 'deferred', at: at(TODAY), reason: 'x' } }));
    await tables.sourceSites.put(site('b22', { priority: 'top', lastCollectedAt: at('2026-11-09') }));
    const h = harness(async () => []);
    h.clock.value = new Date(at('2026-11-10'));
    const run = await runCollection(tables, h.services);
    assert.deepEqual([run.sitesSucceeded, run.sitesDeferred, run.sitesNotDue], [2, 0, 0]);
    assert.deepEqual(h.fetched, ['https://example.com/a1', 'https://example.com/b22'], '未収集のサイトが先に処理されていない');
    const a1 = await tables.sourceSites.get('a1');
    assert.equal(a1?.lastResult?.status, 'success');
    assert.deepEqual(a1?.stats, { runs: 1, changedRuns: 1, eventsSeen: 0 });
  }));

await check('短時間の上限(rate): そのサイトだけ延期して続行。3回続いたら実行を止める', () =>
  withTables(async (tables) => {
    for (const id of ['a1', 'b22', 'c333', 'd4444', 'e55555']) await tables.sourceSites.put(site(id, { priority: 'top' }));
    const h = harness(async (n) => { if (n === 0) return []; throw quota('rate'); });
    const run = await runCollection(tables, h.services);
    // a1 成功 → b22/c333/d4444 が rate で延期(3回連続)→ e55555 は取得せず延期
    assert.equal(run.sitesSucceeded, 1);
    assert.equal(run.sitesDeferred, 4);
    assert.equal(h.fetched.length, 4, '3回連続のあとに取得した');
    assert.ok(run.stoppedReason?.includes('3回続いた'));
    assert.equal(run.sitesFailed, 0);
  }));

await check('rate が続かなければ止まらない(途中で成功すれば連続回数はリセット)', () =>
  withTables(async (tables) => {
    for (const id of ['a1', 'b22', 'c333', 'd4444']) await tables.sourceSites.put(site(id, { priority: 'top' }));
    const h = harness(async (n) => { if (n % 2 === 0) throw quota('rate'); return []; });
    const run = await runCollection(tables, h.services);
    assert.deepEqual([run.sitesSucceeded, run.sitesDeferred, run.stoppedReason], [2, 2, null]);
  }));

await check('当日すでに使った呼び出し数を差し引く(手動の再実行で日次の枠を超えない)', () =>
  withTables(async (tables) => {
    await tables.collectionRuns.put({
      runId: 'run_prev', startedAt: at(TODAY), finishedAt: at(TODAY), sitesProcessed: 0, sitesSucceeded: 0, sitesFailed: 0,
      eventsAdded: 0, eventsUpdated: 0, failures: [], geminiCalls: 15,
    });
    await tables.collectionRuns.put({
      runId: 'run_yesterday', startedAt: at('2026-11-08'), finishedAt: at('2026-11-08'), sitesProcessed: 0, sitesSucceeded: 0, sitesFailed: 0,
      eventsAdded: 0, eventsUpdated: 0, failures: [], geminiCalls: 99,
    });
    const h = harness(async () => []);
    const run = await runCollection(tables, h.services);
    assert.equal(h.limit(), 3, '18 - 15 = 3 になっていない(前日分を数えた可能性)');
    assert.deepEqual(run.callBudget, { limit: 18, usedBefore: 15 });
  }));

await check('呼び出し上限(budget)に達したら、そのサイトと残りを延期(失敗にしない)', () =>
  withTables(async (tables) => {
    for (const id of ['a1', 'b22', 'c333']) await tables.sourceSites.put(site(id, { priority: 'top' }));
    const h = harness(async (n) => { if (n >= 1) throw quota('budget'); return []; });
    const run = await runCollection(tables, h.services);
    assert.deepEqual([run.sitesSucceeded, run.sitesDeferred], [1, 2]);
    assert.equal(run.sitesFailed, 0);
  }));

await check('実行時間の上限: 超えたら残りを延期', () =>
  withTables(async (tables) => {
    for (const id of ['a1', 'b22', 'c333']) await tables.sourceSites.put(site(id, { priority: 'top' }));
    // 1サイト処理するごとに時計が2秒進む。上限1秒なので、2サイト目の前で止まる。
    const h: Harness = harness(async () => { h.clock.value = new Date(h.clock.value.getTime() + 2000); return []; }, { maxRunMs: 1000 });
    const run = await runCollection(tables, h.services);
    assert.deepEqual([run.sitesSucceeded, run.sitesDeferred], [1, 2]);
    assert.ok(run.stoppedReason?.includes('実行時間'), String(run.stoppedReason));
  }));

await check('通常の失敗(取得エラー等)は従来どおり failed で、延期にはしない', () =>
  withTables(async (tables) => {
    await tables.sourceSites.put(site('a1', { priority: 'top' }));
    const h = harness(async () => { throw new CollectError('extract', 'JSON解析に失敗'); });
    const run = await runCollection(tables, h.services);
    assert.deepEqual([run.sitesFailed, run.sitesDeferred], [1, 0]);
    assert.equal((await tables.sourceSites.get('a1'))?.lastResult?.status, 'failed');
    assert.equal((await tables.sourceSites.get('a1'))?.lastCollectedAt, null);
  }));

console.log(failed === 0 ? '\n全ケース PASS' : `\n${failed} 件 FAIL`);
process.exit(failed === 0 ? 0 : 1);
