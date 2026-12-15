// 承認時の座標付与(手動指定 / ジオコーダー注入 / 失敗時 null)の単体確認。外部通信なし。check-validation から呼ばれる。
import assert from 'node:assert/strict';
import { mkdtemp, readdir, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createGeocoderFromEnv } from '../src/adapters/geocoderFromEnv.js';
import { createLocalRuntime } from '../src/adapters/local/localDeps.js';
import { handle } from '../src/core/router.js';
import type { Geocoder } from '../src/ports/geocoder.js';

type Check = (name: string, fn: () => void | Promise<void>) => Promise<void>;
type Body = Record<string, unknown> | undefined;

async function withApp<T>(geocoder: Geocoder, fn: (app: { submit: (loc: string) => Promise<string>; approve: (id: string, body?: Body) => ReturnType<typeof handle>; events: () => Promise<any[]>; status: (id: string) => Promise<string | undefined> }) => Promise<T>): Promise<T> {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-approve-'));
  try {
    const rt = await createLocalRuntime({ LOCAL_DATA_DIR: dir, ADMIN_API_KEY: 'k', OPERATOR_EMAIL: 'ops@example.com', SENDER_EMAIL: 'from@example.com' });
    const deps = { ...rt.deps, geocoder, mailer: { send: async () => undefined } };
    const session = await rt.auth.issueGuest();
    const submit = async (loc: string) => {
      const res = await handle({
        method: 'POST', path: '/submissions', query: {}, headers: {}, userId: session.userId,
        body: JSON.stringify({ eventDraft: { title: '座標テスト', startDate: '2026-12-01', locationName: loc, description: 'd', priceBand: 'free', reservationRequired: false }, applicantContact: '089-111-2222', phonePublishAllowed: false }),
      }, deps);
      return (res.body as { data: { submissionId: string } }).data.submissionId;
    };
    const approve = (id: string, body?: Body) => handle({
      method: 'POST', path: `/admin/submissions/${id}/approve`, query: {}, headers: { 'x-admin-key': 'k' }, body: body === undefined ? undefined : JSON.stringify(body),
    }, deps);
    return await fn({ submit, approve, events: () => deps.tables.events.scan(), status: async (id) => (await deps.tables.submissions.get(id))?.status });
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
}

async function quietly<T>(fn: () => Promise<T>): Promise<{ result: T; warnings: string[] }> {
  const warn = console.warn;
  const warnings: string[] = [];
  console.warn = (...args: unknown[]) => { warnings.push(args.join(' ')); };
  try {
    return { result: await fn(), warnings };
  } finally {
    console.warn = warn;
  }
}

const data = (res: Awaited<ReturnType<typeof handle>>) => (res.body as { data: Record<string, unknown> }).data;
const errCode = (res: Awaited<ReturnType<typeof handle>>) => (res.body as { error?: { code: string } }).error?.code;

async function listTsFiles(dir: string): Promise<string[]> {
  const out: string[] = [];
  for (const e of await readdir(dir, { withFileTypes: true, recursive: true })) {
    if (e.isFile() && e.name.endsWith('.ts')) out.push(join(e.parentPath, e.name));
  }
  return out;
}

export async function runApproveGeocodeChecks(check: Check): Promise<void> {
  await check('承認(座標): ジオコーダーを注入すると locationName で呼ばれ、結果が event とレスポンスに入る', async () => {
    const asked: string[] = [];
    await withApp(async (name) => { asked.push(name); return { lat: 33.84, lng: 132.76 }; }, async (app) => {
      const res = await app.approve(await app.submit('松山城'));
      assert.equal(res.status, 200);
      assert.deepEqual([data(res).latitude, data(res).longitude], [33.84, 132.76]);
      assert.deepEqual(asked, ['松山城']);
      const [ev] = await app.events();
      assert.deepEqual([ev?.latitude, ev?.longitude], [33.84, 132.76]);
    });
  });
  await check('承認(座標): 手動の latitude/longitude が優先され、ジオコーダーは呼ばれない', async () => {
    let calls = 0;
    await withApp(async () => { calls++; return { lat: 34, lng: 133 }; }, async (app) => {
      const res = await app.approve(await app.submit('松山城'), { latitude: 33.9, longitude: 132.9 });
      assert.deepEqual([res.status, data(res).latitude, data(res).longitude, calls], [200, 33.9, 132.9, 0]);
      assert.deepEqual([(await app.events())[0]?.latitude, (await app.events())[0]?.longitude], [33.9, 132.9]);
    });
  });
  await check('承認(座標): 範囲境界(32.9/34.4/132.0/133.7)は受理、片方だけ・範囲外・非数値は 400 で何も変わらない', async () => {
    let calls = 0;
    await withApp(async () => { calls++; return null; }, async (app) => {
      for (const [lat, lng] of [[32.9, 132.0], [34.4, 133.7]]) {
        assert.equal((await app.approve(await app.submit('x'), { latitude: lat, longitude: lng })).status, 200);
      }
      const id = await app.submit('x');
      const eventsBefore = (await app.events()).length;
      const bads: Body[] = [
        { latitude: 33.8 }, { longitude: 132.8 }, { latitude: 33.8, longitude: null }, { latitude: 35.0, longitude: 132.8 }, { latitude: 32.89, longitude: 132.8 },
        { latitude: 33.8, longitude: 133.71 }, { latitude: 33.8, longitude: 131.99 }, { latitude: 91, longitude: 132.8 }, { latitude: '33.8', longitude: '132.8' }, { latitude: 33.8, longitude: Number.MAX_VALUE * 10 },
      ];
      for (const body of bads) {
        const res = await app.approve(id, body);
        assert.deepEqual([res.status, errCode(res)], [400, 'VALIDATION_ERROR'], JSON.stringify(body));
      }
      assert.equal(await app.status(id), 'received');
      assert.equal((await app.events()).length, eventsBefore);
      assert.equal(calls, 0, '検証エラーでジオコーダーを呼んでいる');
    });
  });
  await check('承認(座標): ジオコーダーが null・範囲外・例外でも承認は 200 で座標 null(例外は警告ログ)', async () => {
    const outcomes: Geocoder[] = [async () => null, async () => ({ lat: 35.68, lng: 139.69 }), async () => { throw new Error('GSI down'); }];
    for (const geocoder of outcomes) {
      const { result, warnings } = await quietly(() => withApp(geocoder, async (app) => {
        const id = await app.submit('どこか');
        const res = await app.approve(id);
        assert.equal(res.status, 200);
        assert.deepEqual([data(res).latitude, data(res).longitude], [null, null]);
        assert.deepEqual([(await app.events())[0]?.latitude, (await app.events())[0]?.longitude], [null, null]);
        assert.equal(await app.status(id), 'published');
        return true;
      }));
      assert.ok(result);
      assert.equal(warnings.some((w) => w.includes('[approve]') && w.includes('GSI down')), geocoder === outcomes[2]);
    }
  });
  await check('承認(座標): ボディ省略・空オブジェクトでも従来どおり承認できる / 二重承認は 409', async () => {
    await withApp(async () => null, async (app) => {
      const a = await app.approve(await app.submit('x'));
      const id = await app.submit('x');
      const b = await app.approve(id, {});
      assert.deepEqual([a.status, b.status, (await app.approve(id, {})).status], [200, 200, 409]);
    });
  });
  await check('GEOCODE_DISABLED=1(または true)なら fetch を呼ばず null / 無効でなければ GSI 応答から愛媛県内の座標を採用', async () => {
    let fetched = 0;
    const spy = (async () => { fetched++; return new Response(JSON.stringify([{ properties: { title: '愛媛県松山市丸之内' }, geometry: { coordinates: [132.77, 33.84] } }])); }) as unknown as typeof fetch;
    for (const v of ['1', 'true', 'TRUE']) assert.equal(await createGeocoderFromEnv({ GEOCODE_DISABLED: v }, spy)('松山市丸之内'), null, v);
    assert.equal(fetched, 0);
    assert.deepEqual(await createGeocoderFromEnv({ GEOCODE_DISABLED: '0' }, spy)('松山市丸之内'), { lat: 33.84, lng: 132.77, source: 'gsi' });
    assert.equal(fetched, 1);
    // 住所として場所の文字列に一致しない結果(施設名に対する県庁の座標など)は採用しない。
    assert.equal(await createGeocoderFromEnv({}, spy)('松山城'), null);
    const failing = (async () => { throw new Error('network'); }) as unknown as typeof fetch;
    assert.equal(await createGeocoderFromEnv({}, failing)('松山市丸之内'), null);
  });
  await check('依存方向: src/core は collector / adapters / lambda を import せず、外部HTTP(fetch)も直接呼ばない', async () => {
    const files = await listTsFiles(join(import.meta.dirname, '..', 'src', 'core'));
    assert.ok(files.length > 10);
    for (const f of files) {
      const text = await readFile(f, 'utf8');
      assert.ok(!/from ['"][^'"]*\/(collector|adapters|lambda)\//.test(text), `${f} が core の外側を import している`);
      assert.ok(!/\bfetch\(/.test(text), `${f} が fetch を直接呼んでいる`);
    }
  });
}
