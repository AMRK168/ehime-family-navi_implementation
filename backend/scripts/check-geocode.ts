// 座標(Google Geocoding API / 国土地理院)の取得・保存期間・保守を、外部通信なしで確認する。
//   npm run check-geocode
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createLocalTables } from '../src/adapters/local/fileTable.js';
import { createLocalRuntime } from '../src/adapters/local/localDeps.js';
import { sweepCoordinates } from '../src/collector/coordinates.js';
import { runCollection } from '../src/collector/collect.js';
import { createGeocoder, normalizeLocationQuery, pickGoogleCoordinate } from '../src/collector/geocode.js';
import type { CollectServices } from '../src/collector/services.js';
import { addDays } from '../src/core/dates.js';
import { toEventView } from '../src/core/eventView.js';
import { coordsFields, googleCoordsAgeDays, isGoogleCoordsExpired } from '../src/core/geo.js';
import { handle } from '../src/core/router.js';
import type { EventRecord, SourceSite } from '../src/core/types.js';
import type { Geocoder, LatLng } from '../src/ports/geocoder.js';

const NOW = new Date('2026-11-12T03:00:00Z');
const TODAY = '2026-11-12';
// テスト用の偽キー。本物と同じ形(AIza…)だが、GitHub の秘密情報検出に誤検知されないよう実行時に組み立てる。
const KEY = ['AIza', 'Sy', 'D'.repeat(33)].join('');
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

// 実測(2026-11-11)したレスポンスの形。
const museum = {
  status: 'OK',
  results: [{
    formatted_address: '日本、〒790-0001 愛媛県松山市一番町３丁目２０', place_id: 'ChIJ_museum', partial_match: true,
    types: ['establishment', 'museum', 'point_of_interest', 'tourist_attraction'],
    geometry: { location: { lat: 33.8415293, lng: 132.7690939 }, location_type: 'ROOFTOP' },
  }],
};
const city = { status: 'OK', results: [{ formatted_address: '日本、愛媛県松山市', types: ['locality', 'political'], geometry: { location: { lat: 33.8355, lng: 132.764 }, location_type: 'APPROXIMATE' } }] };
const prefecture = { status: 'OK', results: [{ formatted_address: '日本、愛媛県', types: ['administrative_area_level_1', 'political'], partial_match: true, geometry: { location: { lat: 33.6, lng: 132.78 }, location_type: 'APPROXIMATE' } }] };

// ---------- 結果の判定 ----------
await check('Google: 施設(establishment)は採用し、place_id と出どころ google を付ける', () => {
  assert.deepEqual(pickGoogleCoordinate(museum), { lat: 33.8415293, lng: 132.7690939, source: 'google', placeId: 'ChIJ_museum' });
});
await check('Google: 市・県など広い範囲(locality / administrative_area)は採用しない(施設の位置にしない)', () => {
  assert.equal(pickGoogleCoordinate(city), null);
  assert.equal(pickGoogleCoordinate(prefecture), null);
});
await check('Google: 番地までの住所は採用。大まか(APPROXIMATE)な住所・一部一致の住所・愛媛県外・結果なしは採用しない', () => {
  const addr = (over: Record<string, unknown>) => ({ status: 'OK', results: [{ formatted_address: '日本、愛媛県松山市丸之内1', types: ['street_address'], geometry: { location: { lat: 33.84, lng: 132.77 }, location_type: 'ROOFTOP' }, ...over }] });
  assert.ok(pickGoogleCoordinate(addr({})));
  assert.equal(pickGoogleCoordinate(addr({ geometry: { location: { lat: 33.84, lng: 132.77 }, location_type: 'APPROXIMATE' } })), null);
  assert.equal(pickGoogleCoordinate(addr({ partial_match: true })), null);
  assert.equal(pickGoogleCoordinate(addr({ geometry: { location: { lat: 35.68, lng: 139.76 }, location_type: 'ROOFTOP' } })), null, '愛媛県外');
  assert.equal(pickGoogleCoordinate(addr({ formatted_address: '日本、東京都千代田区' })), null);
  assert.equal(pickGoogleCoordinate({ status: 'ZERO_RESULTS', results: [] }), null);
  assert.equal(pickGoogleCoordinate({ status: 'REQUEST_DENIED' }), null);
});
await check('Google: 先頭の結果だけを見る(下位の同名施設を拾わない)', () => {
  assert.equal(pickGoogleCoordinate({ status: 'OK', results: [city.results[0], museum.results[0]] }), null);
});

// ---------- geocoder(Google 優先、使えなければ国土地理院) ----------
function fakeFetch(handler: (url: string) => { status?: number; body: unknown }) {
  const urls: string[] = [];
  const f = (async (input: string | URL) => {
    const url = String(input);
    urls.push(url);
    const r = handler(url);
    return new Response(JSON.stringify(r.body), { status: r.status ?? 200 });
  }) as unknown as typeof fetch;
  return { f, urls };
}
const isGoogle = (u: string) => u.includes('maps.googleapis.com');

await check('geocoder: キーがあれば Google を使う。市町名のヒントを付け、愛媛県に限定する', async () => {
  const { f, urls } = fakeFetch(() => ({ body: museum }));
  const g = createGeocoder('ua', f, { googleApiKey: KEY });
  const got = await g('坂の上の雲ミュージアム', { municipality: '松山市' });
  assert.equal(got?.source, 'google');
  assert.equal(urls.length, 1);
  const u = new URL(urls[0] as string);
  assert.equal(u.searchParams.get('address'), '松山市坂の上の雲ミュージアム');
  assert.equal(u.searchParams.get('components'), 'country:JP|administrative_area:愛媛県');
  assert.equal(u.searchParams.get('key'), KEY);
  // 場所にすでに市町名があれば、二重に付けない。
  await g('松山市の公園', { municipality: '松山市' });
  assert.equal(new URL(urls[1] as string).searchParams.get('address'), '松山市の公園');
});
await check('geocoder: 同じ(市町名, 場所)は1回だけ問い合わせる。見つからない結果もキャッシュする', async () => {
  const { f, urls } = fakeFetch(() => ({ body: prefecture }));
  const g = createGeocoder('ua', f, { googleApiKey: KEY });
  assert.equal(await g('市内各会場', { municipality: '今治市' }), null);
  assert.equal(await g('市内各会場', { municipality: '今治市' }), null);
  assert.equal(urls.length, 1);
  await g('市内各会場', { municipality: '松山市' });
  assert.equal(urls.length, 2, 'ヒントが違えば別の問い合わせ');
});
await check('geocoder: Google が「見つからない/粗い」と答えたら null。国土地理院には回さない', async () => {
  const { f, urls } = fakeFetch(() => ({ body: city }));
  assert.equal(await createGeocoder('ua', f, { googleApiKey: KEY })('松山市'), null);
  assert.equal(urls.filter((u) => !isGoogle(u)).length, 0);
});
await check('geocoder: キー無効(REQUEST_DENIED)は警告して以降 Google を使わず、国土地理院に切り替える。キーは警告に出さない', async () => {
  const warns: string[] = [];
  const { f, urls } = fakeFetch((u) => (isGoogle(u)
    ? { body: { status: 'REQUEST_DENIED', error_message: `The provided API key ${KEY} is invalid.` } }
    : { body: [{ properties: { title: '愛媛県松山市丸之内' }, geometry: { coordinates: [132.7656, 33.8391] } }] }));
  const g = createGeocoder('ua', f, { googleApiKey: KEY, warn: (m) => warns.push(m) });
  assert.deepEqual(await g('松山市丸之内1番地'), { lat: 33.8391, lng: 132.7656, source: 'gsi' });
  await g('松山市丸之内2番地');
  assert.equal(urls.filter(isGoogle).length, 1, 'REQUEST_DENIED のあとも Google を呼んだ');
  assert.equal(warns.length, 1);
  assert.ok(!warns[0]?.includes(KEY) && warns[0]?.includes('AIza***'), warns[0]);
});
await check('geocoder: 一時的な障害は、その1件だけ国土地理院にして、次回は Google を試す', async () => {
  let n = 0;
  const { f, urls } = fakeFetch((u) => (isGoogle(u) ? (++n === 1 ? { body: { status: 'UNKNOWN_ERROR' } } : { body: museum }) : { body: [] }));
  const g = createGeocoder('ua', f, { googleApiKey: KEY, warn: () => undefined });
  assert.equal(await g('施設A'), null);
  assert.equal((await g('施設B'))?.source, 'google');
  assert.equal(urls.filter(isGoogle).length, 2);
});
await check('geocoder: Google への問い合わせは上限(maxGoogleCalls)まで。超えたら国土地理院のみ(課金の暴走防止)', async () => {
  const warns: string[] = [];
  const { f, urls } = fakeFetch((u) => ({ body: isGoogle(u) ? museum : [] }));
  const g = createGeocoder('ua', f, { googleApiKey: KEY, maxGoogleCalls: 2, warn: (m) => warns.push(m) });
  for (const n of ['a', 'b', 'c', 'd']) await g(`施設${n}`);
  assert.equal(urls.filter(isGoogle).length, 2);
  assert.equal(warns.length, 1);
});
await check('geocoder: キーが無ければ Google を呼ばない', async () => {
  const { f, urls } = fakeFetch(() => ({ body: [] }));
  await createGeocoder('ua', f)('施設');
  assert.equal(urls.filter(isGoogle).length, 0);
});

await check('場所名の整形: 「周辺」「ほか」「括弧」「階数」「前特別会場」を除き、括弧内の市町名はヒントにする。複数あれば最初の1つ', () => {
  const q = (s: string) => normalizeLocationQuery(s);
  // 実測: 装飾付きだと別の場所に一致した(道後温泉本館周辺(松山市) → 8km離れた北吉田町)。
  assert.deepEqual(q('道後温泉本館周辺(松山市)'), { query: '道後温泉本館', municipality: '松山市' });
  assert.equal(q('今治市波方支所周辺').query, '今治市波方支所');
  assert.equal(q('イオンモール今治新都市ほか6会場').query, 'イオンモール今治新都市');
  assert.equal(q('今治市中央公民館・今治市総合福祉センターほか').query, '今治市中央公民館');
  assert.equal(q('村上海賊ミュージアム前特別会場').query, '村上海賊ミュージアム');
  assert.equal(q('アシックス里山スタジアム前発着').query, 'アシックス里山スタジアム');
  assert.equal(q('来島海峡サービスエリア２階（リフレッシュルーム）').query, '来島海峡サービスエリア');
  assert.equal(q('みなと交流センター はーばりー『海のコンコース』').query, 'みなと交流センター はーばりー');
  assert.deepEqual(q('中山池自然公園（宇和島市三間町黒井地）'), { query: '中山池自然公園', municipality: '宇和島市' });
  assert.equal(q('富田ふ頭コンテナターミナル等').query, '富田ふ頭コンテナターミナル');
  // 駅前など、名前の一部の「前」は残す。整形で空になるときは元の文字列。
  assert.equal(q('伊予西条駅前広場').query, '伊予西条駅前広場');
  assert.equal(q('周辺').query, '周辺');
});
await check('geocoder: Google には整形した施設名で問い合わせる(括弧の市町名がヒントより優先)', async () => {
  const { f, urls } = fakeFetch(() => ({ body: museum }));
  const g = createGeocoder('ua', f, { googleApiKey: KEY });
  await g('道後温泉本館周辺(松山市)', { municipality: '今治市' });
  assert.equal(new URL(urls[0] as string).searchParams.get('address'), '松山市道後温泉本館');
  await g('道後温泉本館', { municipality: '松山市' });
  assert.equal(urls.length, 1, '整形後に同じ検索語なのに、2回問い合わせた');
});
// ---------- 保存期間(Google の規約: 緯度経度は30日まで) ----------
const evt = (id: string, over: Partial<EventRecord> = {}): EventRecord => ({
  eventId: id, title: id, description: null, locationName: '坂の上の雲ミュージアム', latitude: 33.84, longitude: 132.77,
  startDate: addDays(TODAY, 3), endDate: addDays(TODAY, 3), category: 'exhibition', imageKey: null, imageUrl: null,
  source: 'ai_collected', sourceSiteId: 's', sourceUrl: 'https://example.com', displayDeadline: null, completeness: 'full',
  missingFields: [], createdAt: '2026-10-01T00:00:00Z', ...over,
});
const daysAgo = (n: number) => new Date(NOW.getTime() - n * 86_400_000).toISOString();

await check('期限: google の座標だけが対象。28日で期限切れ、日時不明は期限切れ扱い、manual / gsi / 出どころ無しは対象外', () => {
  const g = (n: number) => ({ coordsSource: 'google' as const, coordsAt: daysAgo(n) });
  assert.equal(isGoogleCoordsExpired(g(27), NOW), false);
  assert.equal(isGoogleCoordsExpired(g(28), NOW), true);
  assert.equal(isGoogleCoordsExpired({ coordsSource: 'google' }, NOW), true);
  for (const s of ['manual', 'gsi', undefined] as const) assert.equal(isGoogleCoordsExpired({ coordsSource: s, coordsAt: daysAgo(400) }, NOW), false);
  assert.equal(googleCoordsAgeDays({ coordsSource: 'manual', coordsAt: daysAgo(5) }, NOW), null);
});
await check('API出力: 期限を過ぎた google の座標は出さない(掃除が遅れても出さない)', () => {
  const ctx = { req: { origin: 'http://localhost:3000' }, deps: { config: { assetBaseUrl: '' } } } as never;
  // toEventView は実際の現在時刻で期限を判定するため、ここだけは固定の NOW ではなく実時刻からの日数で作る。
  const realDaysAgo = (n: number) => new Date(Date.now() - n * 86_400_000).toISOString();
  const fresh = toEventView(evt('a', { coordsSource: 'google', coordsAt: realDaysAgo(10) }), ctx);
  const old = toEventView(evt('b', { coordsSource: 'google', coordsAt: realDaysAgo(40) }), ctx);
  const manual = toEventView(evt('c', { coordsSource: 'manual', coordsAt: realDaysAgo(400) }), ctx);
  assert.deepEqual([fresh.latitude, old.latitude, old.longitude, manual.latitude], [33.84, null, null, 33.84]);
});
await check('coordsFields: 出どころ・取得日時・place_id・試行日時を保存項目にする。座標なしは試行日時だけ', () => {
  assert.deepEqual(coordsFields({ lat: 1, lng: 2, source: 'google', placeId: 'p' }, 'NOW', 'T'), { coordsSource: 'google', coordsAt: 'NOW', placeId: 'p', coordsTriedAt: 'T' });
  assert.deepEqual(coordsFields({ lat: 1, lng: 2, source: 'google', at: 'OLD' }, 'NOW'), { coordsSource: 'google', coordsAt: 'OLD' });
  assert.deepEqual(coordsFields(null, 'NOW', 'T'), { coordsTriedAt: 'T' });
});

async function withTables<T>(fn: (t: ReturnType<typeof createLocalTables>) => Promise<T>): Promise<T> {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-geo-'));
  try { return await fn(createLocalTables(dir)); } finally { await rm(dir, { recursive: true, force: true }); }
}
const fixedGeocoder = (calls: string[], result: LatLng | null = { lat: 33.9, lng: 132.9, source: 'google', placeId: 'p2' }): Geocoder =>
  async (name) => { calls.push(name); return result; };

await check('保守: 21日を過ぎた google 座標は、開催前なら取り直す(期限の前に更新)', () => withTables(async (t) => {
  await t.events.put(evt('upcoming', { coordsSource: 'google', coordsAt: daysAgo(22) }));
  const calls: string[] = [];
  const r = await sweepCoordinates(t, fixedGeocoder(calls), NOW);
  assert.equal(r.refreshed, 1);
  const e = await t.events.get('upcoming');
  assert.deepEqual([e?.latitude, e?.coordsSource, e?.coordsAt, e?.placeId], [33.9, 'google', NOW.toISOString(), 'p2']);
}));
await check('保守: 28日を過ぎた座標は、取り直せなければ消す。終了したイベントは問い合わせずに消す。place_id は残す', () => withTables(async (t) => {
  await t.events.put(evt('failing', { coordsSource: 'google', coordsAt: daysAgo(30), placeId: 'keep' }));
  await t.events.put(evt('ended', { coordsSource: 'google', coordsAt: daysAgo(40), startDate: addDays(TODAY, -20), endDate: addDays(TODAY, -19), placeId: 'keep2' }));
  const calls: string[] = [];
  const r = await sweepCoordinates(t, fixedGeocoder(calls, null), NOW);
  assert.equal(r.cleared, 2);
  assert.equal(calls.length, 1, '終了したイベントのために問い合わせた');
  for (const id of ['failing', 'ended']) {
    const e = await t.events.get(id);
    assert.deepEqual([e?.latitude, e?.longitude, e?.coordsSource, e?.coordsAt], [null, null, undefined, undefined], id);
  }
  assert.equal((await t.events.get('failing'))?.placeId, 'keep');
}));
await check('保守: 28日未満で取り直せなかった座標は、まだ消さない', () => withTables(async (t) => {
  await t.events.put(evt('e', { coordsSource: 'google', coordsAt: daysAgo(24) }));
  const r = await sweepCoordinates(t, fixedGeocoder([], null), NOW);
  assert.deepEqual([r.cleared, r.refreshed], [0, 0]);
  assert.equal((await t.events.get('e'))?.latitude, 33.84);
}));
await check('保守: manual / gsi / 出どころ無しの座標は何があっても触らない', () => withTables(async (t) => {
  for (const s of ['manual', 'gsi'] as const) await t.events.put(evt(s, { coordsSource: s, coordsAt: daysAgo(400) }));
  await t.events.put(evt('legacy', { startDate: addDays(TODAY, 3) }));
  const calls: string[] = [];
  const r = await sweepCoordinates(t, fixedGeocoder(calls), NOW);
  assert.deepEqual([r.cleared, r.refreshed, calls.length], [0, 0, 0]);
  assert.equal((await t.events.get('manual'))?.latitude, 33.84);
}));
await check('保守: 座標が無い開催前のイベントは補完を試みる。失敗しても記録し、7日間は試さない。終了したものは試さない', () => withTables(async (t) => {
  await t.events.put(evt('missing', { latitude: null, longitude: null }));
  // 8日後にもまだ開催前であるよう、開催日を遠くにしておく(終了したイベントは再試行しない)。
  await t.events.put(evt('unfindable', { latitude: null, longitude: null, locationName: '市内各会場', startDate: addDays(TODAY, 30), endDate: addDays(TODAY, 30) }));
  await t.events.put(evt('past', { latitude: null, longitude: null, startDate: addDays(TODAY, -9), endDate: addDays(TODAY, -8) }));
  const calls: string[] = [];
  const geo: Geocoder = async (name) => { calls.push(name); return name === '市内各会場' ? null : { lat: 33.8, lng: 132.7, source: 'google' }; };
  const first = await sweepCoordinates(t, geo, NOW);
  assert.deepEqual([first.filled, calls.length], [1, 2]);
  assert.equal((await t.events.get('missing'))?.coordsSource, 'google');
  assert.ok((await t.events.get('unfindable'))?.coordsTriedAt, '失敗の試行が記録されていない');
  assert.equal((await t.events.get('past'))?.coordsTriedAt, undefined);
  const second = await sweepCoordinates(t, geo, NOW);
  assert.deepEqual([second.filled, calls.length], [0, 2], '失敗した場所を再試行した(課金される)');
  // 7日たったら、失敗した場所だけ再試行する。
  const later = await sweepCoordinates(t, geo, new Date(NOW.getTime() + 8 * 86_400_000));
  assert.equal(calls.length, 3);
  assert.deepEqual(calls.slice(2), ['市内各会場'], '失敗した場所だけを再試行する');
  assert.equal(later.filled, 0);
}));
await check('保守: 問い合わせの上限(maxLookups)を超えない。期限切れの削除は上限に関係なく行う', () => withTables(async (t) => {
  for (const id of ['m1', 'm2', 'm3']) await t.events.put(evt(id, { latitude: null, longitude: null }));
  await t.events.put(evt('old', { coordsSource: 'google', coordsAt: daysAgo(35) }));
  const calls: string[] = [];
  const r = await sweepCoordinates(t, fixedGeocoder(calls), NOW, { maxLookups: 1 });
  assert.equal(calls.length, 1);
  assert.ok(r.skipped >= 2);
  assert.ok(r.cleared + r.refreshed >= 1);
}));

// ---------- 収集・承認との結合 ----------
await check('収集: 新しいイベントに座標・出どころ・取得日時を付ける。再利用時は元の取得日時を引き継ぎ、失敗した場所は再試行しない', () => withTables(async (t) => {
  const site: SourceSite = {
    siteId: 'site_a', name: '松山市 イベント', url: 'https://example.com/a', fetchType: 'feed', permissionType: 'public', permissionNote: '',
    enabled: true, priority: 'top', lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: '2026-11-01T00:00:00Z',
  };
  await t.sourceSites.put(site);
  const ics = (extra: string) => `BEGIN:VCALENDAR\nBEGIN:VEVENT\nSUMMARY:秋展\nDTSTART;VALUE=DATE:20261220\nLOCATION:坂の上の雲ミュージアム\nDESCRIPTION:展示${extra}\nEND:VEVENT\nBEGIN:VEVENT\nSUMMARY:巡回展\nDTSTART;VALUE=DATE:20261221\nLOCATION:市内各会場\nDESCRIPTION:展示${extra}\nEND:VEVENT\nEND:VCALENDAR`;
  let body = ics('');
  let clock = NOW;
  const calls: { name: string; hint?: string }[] = [];
  const services: CollectServices = {
    fetchPage: async (url) => ({ url, contentType: '', body }),
    extract: async () => [],
    geocode: async (name, hint) => { calls.push({ name, hint: hint?.municipality }); return name === '市内各会場' ? null : { lat: 33.84, lng: 132.77, source: 'google', placeId: 'pid' }; },
    geminiCalls: () => 0, now: () => clock, dailyBudget: 1000, setCallLimit: () => undefined, maxRunMs: 3_600_000,
  };
  await runCollection(t, services);
  const [a, b] = [(await t.events.scan()).find((e) => e.title === '秋展'), (await t.events.scan()).find((e) => e.title === '巡回展')];
  assert.deepEqual([a?.coordsSource, a?.coordsAt, a?.placeId, a?.municipality], ['google', NOW.toISOString(), 'pid', 'matsuyama']);
  assert.ok(a?.coordsTriedAt && b?.coordsTriedAt && b?.latitude === null);
  assert.deepEqual(calls.map((c) => c.hint), ['松山市', '松山市'], '市町名のヒントを渡していない');

  // 内容が変わった再収集(3日後): 座標は再利用(取得日時は元のまま)、取得できなかった場所は7日未満なので再試行しない。
  body = ics('(更新)');
  clock = new Date(NOW.getTime() + 3 * 86_400_000);
  const before = calls.length;
  await runCollection(t, services);
  const a2 = (await t.events.scan()).find((e) => e.title === '秋展');
  assert.equal(calls.length, before, '再利用できる座標・試行済みの場所のために問い合わせた');
  assert.equal(a2?.coordsAt, NOW.toISOString());

  // 8日後: 取得できなかった場所だけを再試行する(座標のある場所は再利用)。
  body = ics('(更新1.5)');
  clock = new Date(NOW.getTime() + 8 * 86_400_000);
  const beforeRetry = calls.length;
  await runCollection(t, services);
  assert.deepEqual(calls.slice(beforeRetry).map((c) => c.name), ['市内各会場'], '失敗した場所以外を問い合わせた、または再試行しなかった');
  assert.equal((await t.events.scan()).find((e) => e.title === '秋展')?.coordsAt, NOW.toISOString());

  // 22日後: google 座標は21日を過ぎたので取り直す。
  body = ics('(更新2)');
  clock = new Date(NOW.getTime() + 22 * 86_400_000);
  await runCollection(t, services);
  assert.equal((await t.events.scan()).find((e) => e.title === '秋展')?.coordsAt, clock.toISOString());
}));
await check('承認: 運営が指定した座標は manual(期限なし)。自動取得は出どころ(google)と取得日時を保存', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-approve-'));
  try {
    const rt = await createLocalRuntime({ LOCAL_DATA_DIR: dir, ADMIN_API_KEY: 'k', GEOCODE_DISABLED: '1' });
    const hints: (string | undefined)[] = [];
    const deps = { ...rt.deps, geocoder: (async (_n: string, h?: { municipality?: string }) => { hints.push(h?.municipality); return { lat: 33.84, lng: 132.77, source: 'google' as const, placeId: 'pid' }; }) as Geocoder };
    const session = await rt.auth.issueGuest();
    const submit = async (title: string, loc: string) => {
      const r = await handle({ method: 'POST', path: '/submissions', query: {}, headers: {}, userId: session.userId,
        body: JSON.stringify({ eventDraft: { title, startDate: addDays(TODAY, 5), endDate: addDays(TODAY, 5), locationName: loc, description: 'd', priceBand: 'free', reservationRequired: false }, applicantContact: '089-111-2222', phonePublishAllowed: false }) }, deps);
      return (r.body as { data: { submissionId: string } }).data.submissionId;
    };
    const approve = async (id: string, body: unknown) => handle({ method: 'POST', path: `/admin/submissions/${id}/approve`, query: {}, headers: { 'x-admin-key': 'k' }, userId: undefined, body: JSON.stringify(body) }, deps);
    const auto = await approve(await submit('自動', '今治市の公民館'), {});
    const manual = await approve(await submit('手動', '名前だけの会場'), { latitude: 33.9, longitude: 132.9 });
    const events = await rt.deps.tables.events.scan();
    const a = events.find((e) => e.title === '自動');
    const m = events.find((e) => e.title === '手動');
    assert.equal(auto.status, 200);
    assert.equal(manual.status, 200);
    assert.deepEqual([a?.coordsSource, a?.placeId, !!a?.coordsAt, a?.municipality], ['google', 'pid', true, 'imabari']);
    assert.deepEqual([m?.coordsSource, m?.latitude, m?.coordsTriedAt], ['manual', 33.9, undefined]);
    assert.deepEqual(hints, ['今治市'], 'ヒントが渡っていない / 手動指定なのに問い合わせた');
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

console.log(failed === 0 ? '\n全ケース PASS' : `\n${failed} 件 FAIL`);
process.exit(failed === 0 ? 0 : 1);
