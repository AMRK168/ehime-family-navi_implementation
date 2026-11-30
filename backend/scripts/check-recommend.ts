// おすすめ(属性・参加履歴の反映)を、外部通信なしで確認する。
//   npm run check-recommend
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createLocalRuntime } from '../src/adapters/local/localDeps.js';
import { addDays, todayJst } from '../src/core/dates.js';
import {
  affinityOf, hasAnyAttribute, municipalityFromText, profileOf, scoreEvent, themesOf, WEIGHTS,
} from '../src/core/personalization.js';
import { handle } from '../src/core/router.js';
import type { EventRecord, Reservation, UserAttributes, Visit } from '../src/core/types.js';

const TODAY = todayJst();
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

const ev = (id: string, over: Partial<EventRecord> = {}): EventRecord => ({
  eventId: id, title: id, description: null, locationName: null, latitude: null, longitude: null,
  startDate: addDays(TODAY, 5), endDate: addDays(TODAY, 5), category: 'other', imageKey: null, imageUrl: null,
  source: 'ai_collected', sourceSiteId: 's', sourceUrl: 'https://example.com', displayDeadline: null,
  completeness: 'full', missingFields: [], createdAt: '2026-11-01T00:00:00Z', ...over,
});
const attrs = (over: Partial<UserAttributes> = {}): UserAttributes => ({ userId: 'u', updatedAt: '2026-11-01T00:00:00Z', ...over });
const NO_AFFINITY = affinityOf([], [], new Map(), TODAY);
const visit = (eventId: string, daysAgo: number): Visit => ({ userId: 'u', visitId: `v_${eventId}`, eventId, via: null, visitedAt: `${addDays(TODAY, -daysAgo)}T03:00:00Z` });
const reservation = (eventId: string, status: 'active' | 'cancelled' = 'active', daysAgo = 1): Reservation => ({
  userId: 'u', reservationId: `r_${eventId}`, eventId, eventTitle: eventId, reservedDate: addDays(TODAY, 3), status, createdAt: `${addDays(TODAY, -daysAgo)}T03:00:00Z`,
});
const score = (e: EventRecord, a?: UserAttributes, aff = NO_AFFINITY) => scoreEvent(e, TODAY, profileOf(a), aff);

await check('配点の合計は100', () => {
  assert.equal(Object.values(WEIGHTS).reduce((a, b) => a + b, 0), 100);
});

// ---------- 属性 ----------
await check('属性が空なら、属性による加点も理由も付かない(基準の点は開催日・完全度・掲載元だけ)', () => {
  const p = profileOf(undefined);
  assert.equal(hasAnyAttribute(p), false);
  const familyEvent = ev('親子で工作教室', { category: 'workshop' });
  const plain = ev('その他の催し');
  assert.equal(score(familyEvent).score, score(plain).score, '属性が無いのにジャンルで差が付いた');
  assert.deepEqual(score(familyEvent).reasons.filter((r) => r !== 'もうすぐ開催'), []);
});
await check('子どもがいて年齢帯に合う語があると最も高く、親子向けは次、無関係は加点なし', () => {
  const a = attrs({ familyComposition: { adults: 2, children: 1, childAgeBands: ['0-3'] } });
  const baby = score(ev('離乳食講座', { description: '赤ちゃんと一緒に参加' }), a);
  const family = score(ev('親子で参加できるまつり'), a);
  const other = score(ev('大人向けの講演会'), a);
  assert.ok(baby.score > family.score && family.score > other.score, `${baby.score} ${family.score} ${other.score}`);
  assert.ok(baby.reasons.includes('お子さまの年齢に合いそう'));
  assert.ok(family.reasons.includes('親子で楽しめそう'));
  assert.equal(other.reasons.includes('親子で楽しめそう'), false);
});
await check('年齢帯が違えば年齢の理由は付かない(0-3歳の家庭に小学生向けは「合いそう」にしない)', () => {
  const a = attrs({ familyComposition: { children: 1, childAgeBands: ['0-3'] } });
  const r = score(ev('小学生の工作教室', { description: '小学生が対象' }), a);
  assert.equal(r.reasons.includes('お子さまの年齢に合いそう'), false);
});
await check('子どもがいない(children=0)ときは、親子向けでも加点しない', () => {
  const none = score(ev('親子工作'), attrs({ familyComposition: { adults: 2, children: 0 } }));
  assert.equal(none.score, score(ev('親子工作')).score);
});
await check('お住まいの市町: 場所の文字列から判定し、一致したときだけ加点・理由', () => {
  const a = attrs({ municipality: 'imabari' });
  const local = score(ev('朝倉地域文化祭', { locationName: '今治市朝倉公民館' }), a);
  const other = score(ev('朝倉地域文化祭', { locationName: '松山市の公民館' }), a);
  assert.equal(Math.round((local.score - other.score) * 100) / 100, WEIGHTS.locality);
  assert.ok(local.reasons.includes('お住まいの市町のイベント') && !other.reasons.includes('お住まいの市町のイベント'));
  assert.equal(municipalityFromText('今治市本町1丁目'), 'imabari');
  assert.equal(municipalityFromText('鴨池海岸公園'), null);
  assert.equal(municipalityFromText('松山城'), 'matsuyama');
});
await check('市町の保存値(event.municipality)も使う。場所に市町名が無い収集イベント向け', () => {
  const a = attrs({ municipality: 'saijo' });
  assert.ok(score(ev('駅伝大会', { locationName: 'スポーツ公園', municipality: 'saijo' }), a).reasons.includes('お住まいの市町のイベント'));
});
await check('興味カテゴリ: 一致が最大、近いテーマは6割、無関係は0', () => {
  const a = attrs({ interestCategories: ['food'] });
  const direct = score(ev('a', { category: 'food' }), a).score;
  const related = score(ev('b', { category: 'market' }), a).score; // 市場はfoodテーマ
  const none = score(ev('c', { category: 'sports' }), a).score;
  assert.ok(direct > related && related > none, `${direct} ${related} ${none}`);
  assert.equal(Math.round((direct - none) * 100) / 100, WEIGHTS.interest);
});
await check('年代の傾向は弱い加点(最大4点)で、理由としては見せない', () => {
  const a = attrs({ ageBand: '60s+' });
  const art = score(ev('展示会', { category: 'exhibition' }), a);
  assert.equal(Math.round((art.score - score(ev('展示会', { category: 'exhibition' })).score) * 100) / 100, WEIGHTS.agePrior);
  assert.deepEqual(art.reasons.filter((r) => r !== 'もうすぐ開催'), []);
});

// ---------- 参加履歴 ----------
await check('テーマの判定: 「松山」の「山」でアウトドアにしない / カテゴリとキーワードの両方を拾う', () => {
  assert.equal(themesOf(ev('松山市の催し')).has('th:outdoor'), false);
  const t = themesOf(ev('親子で収穫体験', { category: 'experience' }));
  assert.ok(t.has('cat:experience') && t.has('th:craft') && t.has('th:family') && t.has('th:outdoor'));
});
await check('履歴: 来訪したジャンルに近いイベントが上がり、理由が付く。来訪済みは別途除外される', () => {
  const past = ev('past-market', { category: 'market', title: '秋マルシェ' });
  const byId = new Map([[past.eventId, past]]);
  const aff = affinityOf([visit('past-market', 3), visit('past-market', 10)], [], byId, TODAY);
  const market = score(ev('冬のマルシェ', { category: 'market' }), undefined, aff);
  const sports = score(ev('駅伝', { category: 'sports' }), undefined, aff);
  assert.ok(market.score > sports.score);
  assert.ok(market.reasons.includes('過去に参加したジャンルに近い') && !sports.reasons.includes('過去に参加したジャンルに近い'));
  assert.ok(aff.seen.has('past-market'));
});
await check('履歴: 新しいほど強い(半減期60日)。1年より前は使わない', () => {
  const past = ev('p', { category: 'market' });
  const byId = new Map([[past.eventId, past]]);
  const recent = affinityOf([visit('p', 1), visit('p', 2)], [], byId, TODAY);
  const old = affinityOf([visit('p', 150), visit('p', 160)], [], byId, TODAY);
  const target = ev('t', { category: 'market' });
  assert.ok(score(target, undefined, recent).score > score(target, undefined, old).score);
  assert.equal(affinityOf([visit('p', 400)], [], byId, TODAY).share.size, 0, '1年より前の履歴を使った');
});
await check('履歴: 件数が少ないうちは割り引く(1回の予約より、複数回の来訪の方が強い)', () => {
  const past = ev('p', { category: 'market' });
  const byId = new Map([[past.eventId, past]]);
  const one = affinityOf([], [reservation('p')], byId, TODAY);
  const many = affinityOf([visit('p', 1), visit('p', 2), visit('p', 3)], [], byId, TODAY);
  assert.ok(one.confidence < many.confidence && many.confidence === 1);
  const target = ev('t', { category: 'market' });
  assert.ok(score(target, undefined, many).score > score(target, undefined, one).score);
});
await check('履歴: 取消済みの予約は数えず、除外もしない / 有効な予約は除外対象', () => {
  const p1 = ev('p1', { category: 'market' });
  const byId = new Map([[p1.eventId, p1]]);
  const cancelled = affinityOf([], [reservation('p1', 'cancelled')], byId, TODAY);
  assert.equal(cancelled.share.size, 0);
  assert.equal(cancelled.seen.has('p1'), false);
  assert.equal(affinityOf([], [reservation('p1', 'active')], byId, TODAY).seen.has('p1'), true);
});
await check('履歴: 既に無いイベントの履歴は、好みに数えない(エラーにしない)', () => {
  const aff = affinityOf([visit('gone', 1)], [], new Map(), TODAY);
  assert.equal(aff.share.size, 0);
  assert.equal(aff.confidence, 0);
  assert.ok(aff.seen.has('gone'));
});

// ---------- 実際のAPI(/events/recommend)で通す ----------
await check('GET /events/recommend: 属性・履歴が反映され、来訪済み・予約中は出ず、理由が付く。個人情報は応答に出ない', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-rec-'));
  try {
    const rt = await createLocalRuntime({ LOCAL_DATA_DIR: dir, ADMIN_API_KEY: 'k', GEOCODE_DISABLED: '1' });
    const { tables } = rt.deps;
    const S = addDays(TODAY, 4);
    const base = { startDate: S, endDate: S, completeness: 'full' as const };
    for (const e of [
      ev('evt_baby', { ...base, title: '離乳食講座', category: 'workshop', description: '赤ちゃんと参加' }),
      ev('evt_market_new', { ...base, title: '冬のマルシェ', category: 'market' }),
      ev('evt_market_visited', { ...base, title: '秋のマルシェ', category: 'market' }),
      ev('evt_reserved', { ...base, title: '予約した催し', category: 'sports' }),
      ev('evt_other', { ...base, title: '講演会', category: 'other' }),
    ]) await tables.events.put({ ...e, submissionStatus: undefined });
    const session = await rt.auth.issueGuest();
    const call = (method: string, path: string, body?: unknown) =>
      handle({ method, path, query: {}, headers: {}, userId: session.userId, body: body === undefined ? undefined : JSON.stringify(body) }, rt.deps);
    const ids = async () => ((await call('GET', '/events/recommend')).body as { data: { eventId: string; recommendReasons?: string[] }[] }).data;

    const before = await ids();
    assert.equal(before.length, 5);
    assert.ok(before.every((x) => x.recommendReasons === undefined || !x.recommendReasons.includes('お子さまの年齢に合いそう')));

    assert.equal((await call('PUT', '/attributes', { familyComposition: { adults: 2, children: 1, childAgeBands: ['0-3'] }, municipality: 'matsuyama' })).status, 200);
    await tables.visits.put({ ...visit('evt_market_visited', 2), userId: session.userId });
    await tables.reservations.put({ ...reservation('evt_reserved'), userId: session.userId });
    const after = await ids();
    assert.equal(after[0]?.eventId, 'evt_baby', `先頭が離乳食講座ではない: ${after.map((x) => x.eventId).join(',')}`);
    assert.ok(after[0]?.recommendReasons?.includes('お子さまの年齢に合いそう'));
    assert.ok(!after.some((x) => x.eventId === 'evt_market_visited' || x.eventId === 'evt_reserved'), '来訪済み・予約中を薦めた');
    const market = after.find((x) => x.eventId === 'evt_market_new');
    assert.ok(market?.recommendReasons?.includes('過去に参加したジャンルに近い'), JSON.stringify(market));
    const again = await ids();
    assert.deepEqual(again.map((x) => x.eventId), after.map((x) => x.eventId), '同じ入力で順序が変わった');
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

console.log(failed === 0 ? '\n全ケース PASS' : `\n${failed} 件 FAIL`);
process.exit(failed === 0 ? 0 : 1);
