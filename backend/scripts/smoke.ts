// ローカルサーバー(npm run dev)を起動し、npm run seed でサンプルを投入した状態で全フローを叩く。
// 管理APIの確認には、サーバーと同じ ADMIN_API_KEY を環境変数で渡す。
import { readFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { addDays, todayJst } from '../src/core/dates.js';
import { runBusinessChecks } from './smokeBusiness.js';
import { runThreadChecks } from './smokeThreads.js';

const BASE = process.env.SMOKE_BASE_URL ?? 'http://localhost:3000';
const ADMIN_KEY = process.env.ADMIN_API_KEY ?? '';
const DATA_DIR = resolve(process.env.LOCAL_DATA_DIR || '.local-data');
const TODAY = todayJst();
const RUN = `スモーク${Date.now()}`;
const PRIVATE_PHONE = '090-1234-5678';
const PUBLIC_PHONE = '089-555-0100';

type Json = Record<string, any>;
interface Res {
  status: number;
  json: Json;
  headers: Headers;
  bytes: Buffer;
}

let failed = 0;
let total = 0;
function check(name: string, cond: boolean, detail?: unknown): void {
  total++;
  if (cond) console.log(`PASS  ${name}`);
  else {
    failed++;
    console.log(`FAIL  ${name}${detail === undefined ? '' : `\n      ${typeof detail === 'string' ? detail : JSON.stringify(detail)}`}`);
  }
}
const section = (name: string) => console.log(`\n== ${name}`);

async function call(method: string, path: string, opts: { token?: string; body?: unknown; headers?: Record<string, string>; rawBody?: string | Buffer } = {}): Promise<Res> {
  const headers: Record<string, string> = { ...opts.headers };
  if (opts.token) headers.Authorization = `Bearer ${opts.token}`;
  let body: string | Buffer | undefined = opts.rawBody;
  if (opts.body !== undefined) {
    headers['Content-Type'] = 'application/json';
    body = JSON.stringify(opts.body);
  }
  const res = await fetch(path.startsWith('http') ? path : `${BASE}${path}`, { method, headers, body });
  const bytes = Buffer.from(await res.arrayBuffer());
  let json: Json = {};
  try {
    json = JSON.parse(bytes.toString('utf8')) as Json;
  } catch {
    /* JSON 以外の応答(画像など) */
  }
  return { status: res.status, json, headers: res.headers, bytes };
}

const errCode = (r: Res) => r.json.error?.code as string | undefined;
const ids = (r: Res) => (r.json.data as Json[]).map((e) => e.eventId as string);
async function readTable(name: string): Promise<string> {
  return readFile(join(DATA_DIR, `${name}.json`), 'utf8').catch(() => '');
}

async function guest(): Promise<{ userId: string; token: string; refresh: string }> {
  const r = await call('POST', '/auth/guest', { body: {} });
  return { userId: r.json.data.userId, token: r.json.data.accessToken, refresh: r.json.data.refreshToken };
}

// 到達確認
try {
  await call('GET', '/events');
} catch {
  console.error(`${BASE} に接続できません。先に npm run dev を起動してください。`);
  process.exit(2);
}

section('認証');
const g1 = await call('POST', '/auth/guest', { body: {} });
check('POST /auth/guest 200 と各トークン', g1.status === 200 && !!g1.json.data.userId && !!g1.json.data.accessToken && !!g1.json.data.refreshToken && g1.json.data.expiresIn > 0, g1.json);
const refreshed = await call('POST', '/auth/refresh', { body: { refreshToken: g1.json.data.refreshToken } });
check('POST /auth/refresh 200 で新しい accessToken', refreshed.status === 200 && !!refreshed.json.data.accessToken, refreshed.json);
check('refresh に無効トークンは 401 UNAUTHORIZED', (await call('POST', '/auth/refresh', { body: { refreshToken: 'x.y' } })).status === 401);
check('refresh にアクセストークンを渡すと 401', (await call('POST', '/auth/refresh', { body: { refreshToken: g1.json.data.accessToken } })).status === 401);
check('refresh のボディ欠落は 400 VALIDATION_ERROR', errCode(await call('POST', '/auth/refresh', { body: {} })) === 'VALIDATION_ERROR');
const u1 = { userId: g1.json.data.userId as string, token: refreshed.json.data.accessToken as string };
const u2 = await guest();

check('トークン無しは 401 UNAUTHORIZED', errCode(await call('GET', '/events')) === 'UNAUTHORIZED');
check('不正トークンは 401', (await call('GET', '/events', { token: 'abc.def' })).status === 401);
check('リフレッシュトークンをアクセストークンとして使うと 401', (await call('GET', '/events', { token: g1.json.data.refreshToken })).status === 401);

section('イベント検索');
const all = await call('GET', '/events?limit=50', { token: u1.token });
check('GET /events 200 + pagination', all.status === 200 && Array.isArray(all.json.data) && 'hasMore' in all.json.pagination, all.json);
check('既定では終了済みイベントを除外', !ids(all).includes('evt_sample08') && !ids(all).includes('evt_sample09') && ids(all).includes('evt_sample01'));
const p1 = await call('GET', '/events?limit=3', { token: u1.token });
const p2 = await call('GET', `/events?limit=3&cursor=${encodeURIComponent(p1.json.pagination.nextCursor)}`, { token: u1.token });
check('ページング: nextCursor で次ページ(重複なし)', p1.json.pagination.hasMore === true && ids(p2).length > 0 && ids(p1).every((i) => !ids(p2).includes(i)));
check('不正な cursor / limit は 400', (await call('GET', '/events?cursor=!!', { token: u1.token })).status === 400 && (await call('GET', '/events?limit=0', { token: u1.token })).status === 400);
const kw = await call('GET', `/events?keyword=${encodeURIComponent('松山 サンプル')}&limit=50`, { token: u1.token });
check('keyword: 空白区切りAND部分一致', ids(kw).includes('evt_sample01') && !ids(kw).includes('evt_sample03'), ids(kw));
const kwHalf = await call('GET', `/events?keyword=${encodeURIComponent('ﾏﾙｼｪ')}`, { token: u1.token });
check('keyword: 半角カナ→全角に正規化して一致', ids(kwHalf).includes('evt_sample02'), ids(kwHalf));
const cat = await call('GET', '/events?category=festival&limit=50', { token: u1.token });
check('category フィルタ', cat.json.data.length > 0 && cat.json.data.every((e: Json) => e.category === 'festival'));
const future = await call('GET', `/events?dateFrom=${addDays(TODAY, 25)}&dateTo=${addDays(TODAY, 35)}&limit=50`, { token: u1.token });
check('dateFrom/dateTo: 期間が重なるものだけ', ids(future).includes('evt_sample10') && !ids(future).includes('evt_sample01'), ids(future));
const past = await call('GET', `/events?dateFrom=${addDays(TODAY, -25)}&dateTo=${addDays(TODAY, -15)}&limit=50`, { token: u1.token });
check('日付指定があれば終了済みも検索できる', ids(past).includes('evt_sample08'), ids(past));
const box = await call('GET', '/events?bbox=132.6,33.7,132.9,33.95&limit=50', { token: u1.token });
check('bbox: 範囲内のみ(緯度経度 null は除外)', ids(box).includes('evt_sample01') && !ids(box).includes('evt_sample03') && !ids(box).includes('evt_sample07') &&
  box.json.data.every((e: Json) => e.latitude >= 33.7 && e.latitude <= 33.95 && e.longitude >= 132.6 && e.longitude <= 132.9), ids(box));
check('不正な bbox / 日付は 400', (await call('GET', '/events?bbox=1,2,3', { token: u1.token })).status === 400 && (await call('GET', '/events?dateFrom=2026-02-30', { token: u1.token })).status === 400);
const newest = await call('GET', '/events?sort=newest&limit=50', { token: u1.token });
check('sort=newest は createdAt 降順', newest.json.data.every((e: Json, i: number, a: Json[]) => i === 0 || (a[i - 1] as Json).createdAt >= e.createdAt));
const byStart = all.json.data.map((e: Json) => e.startDate ?? '9999');
check('既定は startDate 昇順', byStart.every((s: string, i: number) => i === 0 || (byStart[i - 1] as string) <= s));
check('sort の不正値は 400', (await call('GET', '/events?sort=x', { token: u1.token })).status === 400);
const detail = await call('GET', '/events/evt_sample02', { token: u1.token });
check('GET /events/{id}: AI収集は sourceUrl と completeness を持つ', detail.status === 200 && detail.json.data.source === 'ai_collected' && /^https:/.test(detail.json.data.sourceUrl) && detail.json.data.completeness === 'full', detail.json);
check('存在しないイベントは 404 NOT_FOUND', errCode(await call('GET', '/events/evt_nope', { token: u1.token })) === 'NOT_FOUND');
const partial = (await call('GET', '/events/evt_sample03', { token: u1.token })).json.data;
check('partial: missingFields と null 項目', partial.completeness === 'partial' && partial.missingFields.includes('description') && partial.description === null);

section('おすすめ');
const rec0 = await call('GET', '/events/recommend?limit=50', { token: u1.token });
check('GET /events/recommend 200(終了済みなし)', rec0.status === 200 && rec0.json.data.length > 0 && !ids(rec0).includes('evt_sample08'), rec0.json);
check('limit を守る', (await call('GET', '/events/recommend?limit=2', { token: u1.token })).json.data.length === 2);
// 順位はサンプルのイベントの中だけで比べる(途中の掲載申請でイベントが増えても比較が崩れないように)。
const sampleRank = (r: Res, id: string) => ids(r).filter((i) => i.startsWith('evt_sample')).indexOf(id);
const rank0 = sampleRank(rec0, 'evt_sample06');

section('予約');
const rsv = await call('POST', '/reservations', { token: u1.token, body: { eventId: 'evt_sample04', reservedDate: TODAY } });
check('POST /reservations 201', rsv.status === 201 && /^rsv_/.test(rsv.json.data.reservationId) && rsv.json.data.status === 'active', rsv.json);
const dup = await call('POST', '/reservations', { token: u1.token, body: { eventId: 'evt_sample04', reservedDate: TODAY } });
check('同一ユーザー×イベント×日の重複は 409 DUPLICATE_RESERVATION', dup.status === 409 && errCode(dup) === 'DUPLICATE_RESERVATION' && dup.json.error.message === 'この日はすでに予定に入れています', dup.json);
check('開催期間外は 400', (await call('POST', '/reservations', { token: u1.token, body: { eventId: 'evt_sample04', reservedDate: addDays(TODAY, 30) } })).status === 400);
check('実在しない日付 / 形式違いは 400', (await call('POST', '/reservations', { token: u1.token, body: { eventId: 'evt_sample04', reservedDate: '2026-02-30' } })).status === 400 &&
  (await call('POST', '/reservations', { token: u1.token, body: { eventId: 'evt_sample04', reservedDate: '2026/11/01' } })).status === 400);
check('存在しないイベントは 404', (await call('POST', '/reservations', { token: u1.token, body: { eventId: 'evt_nope', reservedDate: TODAY } })).status === 404);
check('eventId 欠落は 400', (await call('POST', '/reservations', { token: u1.token, body: { reservedDate: TODAY } })).status === 400);
check('開催日未定のイベントは 400', (await call('POST', '/reservations', { token: u1.token, body: { eventId: 'evt_sample12', reservedDate: TODAY } })).status === 400);
const rl = await call('GET', '/reservations', { token: u1.token });
check('GET /reservations に載る(eventTitle 付き)', rl.json.data.some((r: Json) => r.reservationId === rsv.json.data.reservationId && r.eventTitle.includes('大洲城') && r.status === 'active'), rl.json);
check('month フィルタ', (await call('GET', `/reservations?month=${TODAY.slice(0, 7)}`, { token: u1.token })).json.data.length === 1 && (await call('GET', '/reservations?month=1999-01', { token: u1.token })).json.data.length === 0);
check('他ユーザーの予約は見えない・消せない', (await call('GET', '/reservations', { token: u2.token })).json.data.length === 0 &&
  (await call('DELETE', `/reservations/${rsv.json.data.reservationId}`, { token: u2.token })).status === 404);
const cancel = await call('DELETE', `/reservations/${rsv.json.data.reservationId}`, { token: u1.token });
check('DELETE /reservations/{id} で cancelled', cancel.status === 200 && cancel.json.data.status === 'cancelled', cancel.json);
check('キャンセル後は一覧から消える', (await call('GET', '/reservations', { token: u1.token })).json.data.length === 0);
check('キャンセル後は同じ日に再予約できる', (await call('POST', '/reservations', { token: u1.token, body: { eventId: 'evt_sample04', reservedDate: TODAY } })).status === 201);
check('存在しない予約の削除は 404', (await call('DELETE', '/reservations/rsv_nope', { token: u1.token })).status === 404);

section('来訪記録');
const v1 = await call('POST', '/visits', { token: u1.token, body: { eventId: 'evt_sample02', via: 'recommend' } });
check('POST /visits 201', v1.status === 201 && /^vst_/.test(v1.json.data.visitId), v1.json);
const v1b = await call('POST', '/visits', { token: u1.token, body: { eventId: 'evt_sample02' } });
check('同一ユーザー×イベントは重複登録せず既存を返す(200)', v1b.status === 200 && v1b.json.data.visitId === v1.json.data.visitId, v1b.json);
check('GET /visits に載る', (await call('GET', '/visits', { token: u1.token })).json.data.some((v: Json) => v.visitId === v1.json.data.visitId && v.eventId === 'evt_sample02'));
check('他ユーザーには見えない・消せない', (await call('GET', '/visits', { token: u2.token })).json.data.length === 0 && (await call('DELETE', `/visits/${v1.json.data.visitId}`, { token: u2.token })).status === 404);
check('存在しないイベントは 404 / via 不正は 400', (await call('POST', '/visits', { token: u1.token, body: { eventId: 'evt_nope' } })).status === 404 &&
  (await call('POST', '/visits', { token: u1.token, body: { eventId: 'evt_sample02', via: 'A B' } })).status === 400);
const vd = await call('DELETE', `/visits/${v1.json.data.visitId}`, { token: u1.token });
check('DELETE /visits/{id} で removed', vd.status === 200 && vd.json.data.status === 'removed' && (await call('GET', '/visits', { token: u1.token })).json.data.length === 0, vd.json);

section('画像アップロード');
check('presign: image/gif は 400', (await call('POST', '/uploads/presign', { token: u1.token, body: { contentType: 'image/gif' } })).status === 400);
check('presign: contentLength が5MB超は 400', (await call('POST', '/uploads/presign', { token: u1.token, body: { contentType: 'image/png', contentLength: 5 * 1024 * 1024 + 1 } })).status === 400);
const ps = await call('POST', '/uploads/presign', { token: u1.token, body: { contentType: 'image/jpeg' } });
const imageKey: string = ps.json.data?.imageKey ?? '';
check('presign: uploads/<uuid>.jpg と uploadUrl', ps.status === 200 && /^uploads\/[0-9a-f-]{36}\.jpg$/.test(imageKey) && ps.json.data.uploadUrl.includes(imageKey), ps.json);
const bytes = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5]);
const put = await call('PUT', ps.json.data.uploadUrl, { rawBody: bytes, headers: { 'Content-Type': 'image/jpeg' } });
check('presign URL への PUT が成功', put.status === 200, put.status);
const got = await call('GET', `/_local/files/${imageKey}`);
check('GET /_local/files/{key} で同じ内容が返る', got.status === 200 && got.bytes.equals(bytes) && got.headers.get('content-type') === 'image/jpeg');
check('Content-Type 不一致の PUT は 400', (await call('PUT', ps.json.data.uploadUrl, { rawBody: bytes, headers: { 'Content-Type': 'image/png' } })).status === 400);
check('不正なキー(パス traversal)の PUT は 400', (await call('PUT', `${BASE}/_local/upload/uploads/..%2f..%2fx.jpg`, { rawBody: bytes, headers: { 'Content-Type': 'image/jpeg' } })).status === 400);
const big = await call('POST', '/uploads/presign', { token: u1.token, body: { contentType: 'image/png' } });
check('5MB超の PUT は拒否(413)', (await call('PUT', big.json.data.uploadUrl, { rawBody: Buffer.alloc(5 * 1024 * 1024 + 1), headers: { 'Content-Type': 'image/png' } })).status === 413);

section('掲載申請');
const draft = {
  title: `${RUN} 公開しない電話`, startDate: addDays(TODAY, 9), endDate: addDays(TODAY, 10), locationName: '松山市(サンプル会場)', description: 'スモークテスト用の架空イベントです', imageKey,
  priceBand: 'upTo1000', hours: { mode: 'daily', slots: [{ open: '10:00', close: '12:00' }, { open: '13:00', close: '16:00' }] }, hoursNote: '最終受付は15:30', reservationRequired: true,
};
const subBase = { eventDraft: draft, applicantContact: PRIVATE_PHONE, phonePublishAllowed: false };
const bad = async (patch: Json) => (await call('POST', '/submissions', { token: u1.token, body: { ...subBase, ...patch } })).status;
check('必須欠落は 400 VALIDATION_ERROR', (await bad({ eventDraft: { ...draft, title: '' } })) === 400 && (await bad({ eventDraft: { ...draft, locationName: undefined } })) === 400 &&
  (await bad({ eventDraft: { ...draft, description: undefined } })) === 400 && (await bad({ eventDraft: { ...draft, startDate: undefined } })) === 400 &&
  (await bad({ applicantContact: undefined })) === 400 && (await bad({ phonePublishAllowed: undefined })) === 400 && (await bad({ eventDraft: undefined })) === 400);
check('不正な電話番号・日付・imageKey・日付順は 400', (await bad({ applicantContact: 'abc' })) === 400 && (await bad({ eventDraft: { ...draft, startDate: 'あした' } })) === 400 &&
  (await bad({ eventDraft: { ...draft, imageKey: '../../etc/passwd' } })) === 400 && (await bad({ eventDraft: { ...draft, endDate: addDays(TODAY, 1) } })) === 400);
check('料金帯: 欠落・unknown・不正値は 400', (await bad({ eventDraft: { ...draft, priceBand: undefined } })) === 400 &&
  (await bad({ eventDraft: { ...draft, priceBand: 'unknown' } })) === 400 && (await bad({ eventDraft: { ...draft, priceBand: '500' } })) === 400);
check('日付は YYYY-MM-DD だけ(時刻付きは 400)', (await bad({ eventDraft: { ...draft, startDate: `${addDays(TODAY, 9)}T10:00:00Z` } })) === 400);
check('開催時間: 終了が開始より前・3つ以上・重なり・曜日の欠け・全曜日休みは 400',
  (await bad({ eventDraft: { ...draft, hours: { mode: 'daily', slots: [{ open: '17:00', close: '10:00' }] } } })) === 400 &&
  (await bad({ eventDraft: { ...draft, hours: { mode: 'daily', slots: [{ open: '09:00', close: '10:00' }, { open: '11:00', close: '12:00' }, { open: '13:00', close: '14:00' }] } } })) === 400 &&
  (await bad({ eventDraft: { ...draft, hours: { mode: 'daily', slots: [{ open: '09:00', close: '12:00' }, { open: '11:00', close: '14:00' }] } } })) === 400 &&
  (await bad({ eventDraft: { ...draft, hours: { mode: 'weekly', days: { mon: [] } } } })) === 400 &&
  (await bad({ eventDraft: { ...draft, hours: { mode: 'weekly', days: { sun: [], mon: [], tue: [], wed: [], thu: [], fri: [], sat: [] } } } })) === 400);
check('ホームページの URL: 任意。http/https 以外は 400', (await bad({ eventDraft: { ...draft, websiteUrl: 'javascript:alert(1)' } })) === 400 &&
  (await bad({ eventDraft: { ...draft, websiteUrl: 'www.example.com' } })) === 400);
check('事前の予約の要否: 欠落・不正値は 400', (await bad({ eventDraft: { ...draft, reservationRequired: undefined } })) === 400 && (await bad({ eventDraft: { ...draft, reservationRequired: 'yes' } })) === 400);
check('開催日の決め方: 不正な決まり・開催日が1日も無い組み合わせは 400', (await bad({ eventDraft: { ...draft, recurrence: { type: 'every' } } })) === 400 &&
  (await bad({ eventDraft: { ...draft, recurrence: { type: 'dates', dates: [addDays(TODAY, 30)] } } })) === 400 &&
  (await bad({ eventDraft: { ...draft, recurrence: { type: 'dates', dates: [addDays(TODAY, 9)] }, closedDates: [addDays(TODAY, 9)] } })) === 400);
check('お休みの日が開催期間の外は 400', (await bad({ eventDraft: { ...draft, closedDates: [addDays(TODAY, 30)] } })) === 400);
const s1 = await call('POST', '/submissions', { token: u1.token, body: subBase });
check('POST /submissions 201 status=received', s1.status === 201 && /^sub_/.test(s1.json.data.submissionId) && s1.json.data.status === 'received', s1.json);
const draft2 = { ...draft, title: `${RUN} 公開する電話`, imageKey: undefined };
const s2 = await call('POST', '/submissions', { token: u1.token, body: { eventDraft: { ...draft2, websiteUrl: 'https://example.com/shop' }, applicantContact: PUBLIC_PHONE, phonePublishAllowed: true } });
check('電話番号掲載を許可した申請も 201', s2.status === 201, s2.json);

section('運営(admin)');
check('X-Admin-Key 無しは 403 FORBIDDEN', errCode(await call('GET', '/admin/submissions')) === 'FORBIDDEN');
check('X-Admin-Key 不一致は 403', (await call('GET', '/admin/submissions', { headers: { 'X-Admin-Key': 'wrong-key' } })).status === 403);
check('承認もキー無しは 403 で承認されない', (await call('POST', `/admin/submissions/${s1.json.data.submissionId}/approve`, { body: {} })).status === 403);
check('一般ゲストのトークンだけでは admin を使えない', (await call('GET', '/admin/submissions', { token: u1.token })).status === 403);
check('ADMIN_API_KEY を環境変数で渡している(サーバーと同じ値)', ADMIN_KEY !== '');
const adm = { 'X-Admin-Key': ADMIN_KEY };
if (ADMIN_KEY) {
  const list = await call('GET', '/admin/submissions?status=received', { headers: adm });
  const mine = list.json.data?.find((s: Json) => s.submissionId === s1.json.data.submissionId);
  check('GET /admin/submissions に連絡先つきで載る', list.status === 200 && mine?.applicantContact === PRIVATE_PHONE && mine?.status === 'received', list.json);
  check('status の不正値は 400', (await call('GET', '/admin/submissions?status=zzz', { headers: adm })).status === 400);
  const ap1 = await call('POST', `/admin/submissions/${s1.json.data.submissionId}/approve`, { headers: adm, body: { businessName: `${RUN} 事業者A` } });
  check('承認: published + eventId + 新しい事業者 + 掲載期間は承認日+90日', ap1.status === 200 && ap1.json.data.status === 'published' && /^evt_/.test(ap1.json.data.eventId) &&
    /^biz_/.test(ap1.json.data.businessId) && ap1.json.data.businessCreated === true && ap1.json.data.expiresAt === addDays(TODAY, 90) && !('listerCode' in ap1.json.data), ap1.json);
  check('二重承認は 409 CONFLICT', errCode(await call('POST', `/admin/submissions/${s1.json.data.submissionId}/approve`, { headers: adm, body: {} })) === 'CONFLICT');
  check('存在しない申請は 404', (await call('POST', '/admin/submissions/sub_nope/approve', { headers: adm, body: {} })).status === 404);
  const ap2 = await call('POST', `/admin/submissions/${s2.json.data.submissionId}/approve`, { headers: adm, body: {} });
  check('同じアカウントの2件目の申請は、同じ事業者に入る', ap2.json.data?.businessId === ap1.json.data.businessId && ap2.json.data.businessCreated === false, ap2.json);

  section('公開イベントの電話番号');
  const pub1 = (await call('GET', `/events/${ap1.json.data.eventId}`, { token: u2.token })).json.data;
  check('掲載不可: contactPhone のキー自体が存在しない', pub1 && !('contactPhone' in pub1) && pub1.source === 'user_submitted' && pub1.completeness === 'full', pub1);
  const pub2 = (await call('GET', `/events/${ap2.json.data.eventId}`, { token: u2.token })).json.data;
  check('掲載可: contactPhone が入る', pub2?.contactPhone === PUBLIC_PHONE, pub2);
  check('ホームページの URL が公開データに入る / 未入力は null', pub2?.websiteUrl === 'https://example.com/shop' && pub1.websiteUrl === null, { a: pub1.websiteUrl, b: pub2?.websiteUrl });
  const listed = (await call('GET', `/events?keyword=${encodeURIComponent(RUN)}&limit=50`, { token: u2.token })).json.data as Json[];
  check('一覧にも掲載不可の電話番号は出ない / submissionStatus も出ない', listed.length === 2 && listed.every((e) => !JSON.stringify(e).includes(PRIVATE_PHONE) && !('submissionStatus' in e)), listed);
  check('imageUrl が付き、画像を取得できる', typeof pub1.imageUrl === 'string' && pub1.imageUrl.endsWith(`/${imageKey}`) && (await call('GET', pub1.imageUrl)).status === 200, pub1.imageUrl);
  check('公開データ(events)に掲載不可の電話番号が保存されていない', !(await readTable('events')).includes(PRIVATE_PHONE));

  await runBusinessChecks({
    call, check, section, guest, readTable, adm, today: TODAY, run: RUN, u1, u2,
    eventA1: ap1.json.data.eventId, eventA2: ap2.json.data.eventId, businessA: ap1.json.data.businessId, draft, subBase,
  });
  await runThreadChecks({
    call, check, section, guest, adm, run: RUN, u1, u2,
    threadA1: s1.json.data.submissionId, businessA: ap1.json.data.businessId, draft, subBase,
  });

  section('承認時の座標(手動指定 / ジオコーダー無効)');
  check('GEOCODE_DISABLED=1 を環境変数で渡している(サーバーと同じ値。無いと承認時に外部通信する)', ['1', 'true'].includes((process.env.GEOCODE_DISABLED ?? '').toLowerCase()));
  const GEO = `座標${Date.now()}`;
  const geoSub = async (title: string) => (await call('POST', '/submissions', { token: u1.token, body: { ...subBase, eventDraft: { ...draft, title: `${GEO} ${title}`, imageKey: undefined } } })).json.data.submissionId as string;
  const [gManual, gNone] = [await geoSub('手動'), await geoSub('自動なし')];
  const approveGeo = (id: string, body: Json) => call('POST', `/admin/submissions/${id}/approve`, { headers: adm, body });
  const badCoords: Json[] = [{ latitude: 35.68, longitude: 139.69 }, { latitude: 33.8, longitude: 134.5 }, { latitude: 31, longitude: 132.8 }, { latitude: '33.8', longitude: '132.8' }];
  const badRes = await Promise.all(badCoords.map((b) => approveGeo(gManual, b)));
  check('(b) 愛媛県の範囲外・非数値の座標は 400 VALIDATION_ERROR', badRes.every((r) => r.status === 400 && errCode(r) === 'VALIDATION_ERROR'), badRes.map((r) => r.status));
  const halfRes = [await approveGeo(gManual, { latitude: 33.84 }), await approveGeo(gManual, { longitude: 132.77 })];
  check('(c) latitude / longitude の片方だけは 400 VALIDATION_ERROR', halfRes.every((r) => r.status === 400 && errCode(r) === 'VALIDATION_ERROR'), halfRes.map((r) => r.status));
  const stillReceived = await call('GET', '/admin/submissions?status=received', { headers: adm });
  check('400 の承認では申請が received のまま・イベントも作られない', stillReceived.json.data.some((s: Json) => s.submissionId === gManual) &&
    (await call('GET', `/events?keyword=${encodeURIComponent(GEO)}&limit=50`, { token: u2.token })).json.data.length === 0);
  const apManual = await approveGeo(gManual, { latitude: 33.8403, longitude: 132.7658 });
  check('(a) 手動座標で承認 200、レスポンスに latitude/longitude', apManual.status === 200 && apManual.json.data.status === 'published' && apManual.json.data.latitude === 33.8403 && apManual.json.data.longitude === 132.7658, apManual.json);
  const geoBox = await call('GET', '/events?bbox=132.76,33.83,132.77,33.85&limit=50', { token: u2.token });
  check('(a) 手動座標で承認したイベントが bbox 検索にヒットし、座標が一致', ids(geoBox).includes(apManual.json.data.eventId) &&
    geoBox.json.data.find((e: Json) => e.eventId === apManual.json.data.eventId)?.latitude === 33.8403, ids(geoBox));
  const apNone = await approveGeo(gNone, {});
  check('(d) ジオコーダーが null を返しても承認は 200、座標 null', apNone.status === 200 && apNone.json.data.status === 'published' && apNone.json.data.latitude === null && apNone.json.data.longitude === null, apNone.json);
  const wide = await call('GET', '/events?bbox=132.0,32.9,133.7,34.4&limit=50', { token: u2.token });
  check('(d) 座標 null のイベントは bbox に出ない(従来どおり)が、通常検索には出る', !ids(wide).includes(apNone.json.data.eventId) && ids(wide).includes(apManual.json.data.eventId) &&
    ids(await call('GET', `/events?keyword=${encodeURIComponent(GEO)}&limit=50`, { token: u2.token })).includes(apNone.json.data.eventId));

  section('収集元サイト(admin)');
  const site = { name: `${RUN}サイト`, url: 'https://example.com/feed.ics', fetchType: 'feed', permissionType: 'feed', permissionNote: 'スモークテスト' };
  check('permissionType 欠落 / 不正は 400', (await call('POST', '/admin/source-sites', { headers: adm, body: { ...site, permissionType: undefined } })).status === 400 &&
    (await call('POST', '/admin/source-sites', { headers: adm, body: { ...site, permissionType: 'none' } })).status === 400 &&
    (await call('POST', '/admin/source-sites', { headers: adm, body: { ...site, url: 'ftp://x' } })).status === 400);
  const cs = await call('POST', '/admin/source-sites', { headers: adm, body: site });
  const siteId: string = cs.json.data?.siteId;
  check('POST /admin/source-sites 201', cs.status === 201 && /^site_/.test(siteId) && cs.json.data.enabled === true, cs.json);
  check('GET /admin/source-sites に載る', (await call('GET', '/admin/source-sites', { headers: adm })).json.data.some((s: Json) => s.siteId === siteId));
  const us = await call('PUT', `/admin/source-sites/${siteId}`, { headers: adm, body: { enabled: false, permissionNote: '更新' } });
  check('PUT で enabled を切り替え', us.status === 200 && us.json.data.enabled === false && us.json.data.permissionNote === '更新' && us.json.data.name === site.name, us.json);
  const siteDefault = ((await call('GET', '/admin/source-sites', { headers: adm })).json.data as Json[]).find((x) => x.siteId === siteId);
  check('priority 省略は standard(7日)。一覧に intervalDays と suggestedPriority(実績不足は null)が付く',
    cs.json.data.priority === 'standard' && siteDefault?.priority === 'standard' && siteDefault?.intervalDays === 7 && siteDefault?.suggestedPriority === null, siteDefault);
  const badCreate = await call('POST', '/admin/source-sites', { headers: adm, body: { ...site, priority: 'daily' } });
  const badUpdate = await call('PUT', `/admin/source-sites/${siteId}`, { headers: adm, body: { priority: 'bogus' } });
  const topUpdate = await call('PUT', `/admin/source-sites/${siteId}`, { headers: adm, body: { priority: 'top' } });
  const siteAfterTop = ((await call('GET', '/admin/source-sites', { headers: adm })).json.data as Json[]).find((x) => x.siteId === siteId);
  check('priority の不正値は 400 / top に変更すると intervalDays=1(毎日)',
    badCreate.status === 400 && badUpdate.status === 400 && topUpdate.json.data?.priority === 'top' && siteAfterTop?.intervalDays === 1, siteAfterTop);  check('DELETE 200 → 以後 404', (await call('DELETE', `/admin/source-sites/${siteId}`, { headers: adm })).status === 200 && (await call('DELETE', `/admin/source-sites/${siteId}`, { headers: adm })).status === 404);
}

section('属性');
const attrs = { familyComposition: { adults: 2, children: 2, childAgeBands: ['0-3', '7-12'] }, ageBand: '30s', municipality: 'matsuyama', interestCategories: ['food', 'nature'] };
const pa = await call('PUT', '/attributes', { token: u1.token, body: attrs });
check('PUT /attributes 200 saved=true', pa.status === 200 && pa.json.data.saved === true, pa.json);
check('空ボディ(全項目任意)も 200', (await call('PUT', '/attributes', { token: u2.token, body: {} })).status === 200);
check('選択肢外は 400(ageBand / municipality / category / 子の年齢帯)', (await call('PUT', '/attributes', { token: u1.token, body: { ageBand: '25' } })).status === 400 &&
  (await call('PUT', '/attributes', { token: u1.token, body: { municipality: 'tokyo' } })).status === 400 &&
  (await call('PUT', '/attributes', { token: u1.token, body: { interestCategories: ['zzz'] } })).status === 400 &&
  (await call('PUT', '/attributes', { token: u1.token, body: { familyComposition: { childAgeBands: ['99'] } } })).status === 400);
check('自由記述・未知の項目は 400', (await call('PUT', '/attributes', { token: u1.token, body: { nickname: '太郎' } })).status === 400 && (await call('PUT', '/attributes', { token: u1.token, body: { municipality: '松山市の○○町1-2' } })).status === 400);
await call('PUT', '/attributes', { token: u1.token, body: attrs });
const rec1 = await call('GET', '/events/recommend?limit=50', { token: u1.token });
const rank1 = sampleRank(rec1, 'evt_sample06');
check('興味カテゴリ(food)を設定するとカテゴリ一致のイベントが上位に来る', rank1 >= 0 && rank1 < rank0, { rank0, rank1 });
const attrFile = await readTable('attributes');
check('属性データに電話番号・申請内容が混ざらない', !attrFile.includes(PRIVATE_PHONE) && !attrFile.includes(PUBLIC_PHONE) && !attrFile.includes(RUN));
if (ADMIN_KEY) {
  const me = ((await call('GET', '/admin/guests?limit=1000', { headers: adm })).json.data?.items as Json[] | undefined)?.find((g) => g.userId === u1.userId);
  const ok1 = !!me && me.attributes?.ageBand === '30s' && me.attributes.municipality === 'matsuyama' && me.attributes.children === 'with' &&
    me.attributes.childAgeBands.join() === '0-3,7-12' && me.attributes.interests.join() === 'food,nature';
  // 外した予定は数えない(u1 は1件外して1件入れ直している)
  const activeOwn = ((await call('GET', '/reservations', { token: u1.token })).json.data as Json[]).length;
  check('GET /admin/guests: 属性の要約が出る・予定は外したものを数えない', ok1 && me.reservations === activeOwn && activeOwn >= 1, me);
}

section('行動ログ');
const logEv = { eventType: 'event_view', payload: {} };
const okLog = await call('POST', '/logs', {
  token: u1.token,
  body: { events: [
    { eventType: 'event_detail_view', payload: { eventId: RUN, via: 'recommend', phone: PRIVATE_PHONE, contactPhone: PRIVATE_PHONE, nested: { email: 'a@example.com', keep: 1 } }, clientTime: new Date().toISOString() },
    { eventType: 'search_performed', payload: { method: 'keyword', hasKeyword: true, resultCount: 3, name: '太郎', address: '松山市' } },
  ] },
});
check('POST /logs 202 accepted=2', okLog.status === 202 && okLog.json.data.accepted === 2, okLog.json);
const logsBefore = (await readTable('logs')).length;
check('許可リスト外の eventType は 400', errCode(await call('POST', '/logs', { token: u1.token, body: { events: [logEv] } })) === 'VALIDATION_ERROR');
check('1件でも不正なら全体を拒否して何も保存しない', (await call('POST', '/logs', { token: u1.token, body: { events: [{ eventType: 'app_open' }, logEv] } })).status === 400 && (await readTable('logs')).length === logsBefore);
check('51件・0件・配列でない・clientTime 不正は 400', (await call('POST', '/logs', { token: u1.token, body: { events: Array.from({ length: 51 }, () => ({ eventType: 'app_open' })) } })).status === 400 &&
  (await call('POST', '/logs', { token: u1.token, body: { events: [] } })).status === 400 && (await call('POST', '/logs', { token: u1.token, body: { events: 'x' } })).status === 400 &&
  (await call('POST', '/logs', { token: u1.token, body: { events: [{ eventType: 'app_open', clientTime: 'yesterday' }] } })).status === 400);
check('50件ちょうどは受け付ける', (await call('POST', '/logs', { token: u1.token, body: { events: Array.from({ length: 50 }, () => ({ eventType: 'app_open', payload: { isColdStart: true } })) } })).status === 202);
const logsRaw = await readTable('logs');
const saved = (Object.values(JSON.parse(logsRaw) as Record<string, Json>)).find((l) => l.payload?.eventId === RUN);
check('保存されたログ: 禁止キーが除去され、許可キーは残る', !!saved && saved.userId === u1.userId && saved.payload.via === 'recommend' && saved.payload.nested?.keep === 1 &&
  !('phone' in saved.payload) && !('contactPhone' in saved.payload) && !('email' in saved.payload.nested), saved);
check('ログ全体に電話番号・メール・氏名・住所が現れない', !logsRaw.includes(PRIVATE_PHONE) && !logsRaw.includes('a@example.com') && !logsRaw.includes('太郎') && !logsRaw.includes('松山市"'));

section('その他');
check('未定義パスは 404 NOT_FOUND', errCode(await call('GET', '/nothing', { token: u1.token })) === 'NOT_FOUND');
check('JSON が壊れていれば 400', (await call('POST', '/reservations', { token: u1.token, rawBody: '{bad', headers: { 'Content-Type': 'application/json' } })).status === 400);
check('エラー形式は {error:{code,message}}、成功は {data}', Object.keys((await call('GET', '/events/evt_nope', { token: u1.token })).json).join() === 'error' && Object.keys(refreshed.json).includes('data'));

console.log(`\n${total - failed}/${total} PASS${failed ? `, ${failed} FAIL` : ''}`);
process.exit(failed === 0 ? 0 : 1);
