// smoke.ts から呼ぶ: 事業者アカウント・掲載管理・運営への連絡・引き継ぎコード・料金と日程(business_listing_spec_v2.md)。
// とくに「他の事業者の掲載を触れない」ことを確かめる(4.3 の受け入れ基準)。
import { addDays } from '../src/core/dates.js';

type Json = Record<string, any>;
interface Res {
  status: number;
  json: Json;
}
type Call = (method: string, path: string, opts?: { token?: string; body?: unknown; headers?: Record<string, string> }) => Promise<Res>;

export interface BusinessSmokeCtx {
  call: Call;
  check: (name: string, cond: boolean, detail?: unknown) => void;
  section: (name: string) => void;
  guest: () => Promise<{ userId: string; token: string }>;
  readTable: (name: string) => Promise<string>;
  adm: Record<string, string>;
  today: string;
  run: string;
  u1: { userId: string; token: string };
  u2: { userId: string; token: string };
  /** u1 が申請し、承認済みの2件(同じ事業者 A) */
  eventA1: string;
  eventA2: string;
  businessA: string;
  draft: Json;
  subBase: Json;
}

export async function runBusinessChecks(x: BusinessSmokeCtx): Promise<void> {
  const { call, check, section, adm, today, run, u1, u2, eventA1, eventA2, businessA } = x;
  const errCode = (r: Res) => r.json.error?.code as string | undefined;
  const ids = (r: Res) => ((r.json.data ?? []) as Json[]).map((e) => e.eventId as string);

  section('料金・日程の公開データ');
  const pub = (await call('GET', `/events/${eventA1}`, { token: u2.token })).json.data;
  check('公開データに priceBand・hours・closedDates・hoursNote が付く', pub?.priceBand === 'upTo1000' && pub.hours?.mode === 'daily' && pub.hours.slots.length === 2 &&
    Array.isArray(pub.closedDates) && pub.hoursNote === '最終受付は15:30', pub);
  check('公開データに事業者・掲載期間・状態は出ない', !('ownerBusinessId' in pub) && !('expiresAt' in pub) && !('submissionStatus' in pub) && !JSON.stringify(pub).includes(businessA));
  const ai = (await call('GET', '/events/evt_sample02', { token: u2.token })).json.data;
  check('AI 収集のイベントは料金不明・時間未定', ai?.priceBand === 'unknown' && ai.hours?.mode === 'unknown' && ai.closedDates.length === 0, ai);

  section('事業者アカウント');
  check('承認された申請者は事業者(GET /me/business)', (await call('GET', '/me/business', { token: u1.token })).json.data?.isBusiness === true);
  check('一般のゲストは事業者ではない', (await call('GET', '/me/business', { token: u2.token })).json.data?.isBusiness === false);
  const mine = await call('GET', '/my-listings', { token: u1.token });
  check('GET /my-listings: 自分の事業者のイベントだけ(状態・掲載期間つき)', mine.status === 200 && [eventA1, eventA2].every((id) => ids(mine).includes(id)) &&
    !ids(mine).includes('evt_sample01') && mine.json.data.every((e: Json) => e.submissionStatus === 'published' && e.expiresAt === addDays(today, 90)), mine.json);
  check('事業者でなければ GET /my-listings は 403', errCode(await call('GET', '/my-listings', { token: u2.token })) === 'FORBIDDEN');
  check('掲載者コードの API はなくなった', (await call('POST', '/lister-codes/verify', { token: u1.token, body: { code: 'LISTER-AAAA-AAAA' } })).status === 404);

  section('日程の変更(掲載者がすぐ反映)');
  const sched = (eventId: string, body: Json, token = u1.token) => call('PUT', `/my-listings/${eventId}/schedule`, { token, body });
  const day9 = addDays(today, 9);
  const day10 = addDays(today, 10);
  const closed = await sched(eventA1, { closedDates: [day10] });
  check('お休みの日を足すと 200 で反映', closed.status === 200 && closed.json.data.closedDates.join() === day10, closed.json);
  check('お休みの日は予約できない(400)', (await call('POST', '/reservations', { token: u2.token, body: { eventId: eventA1, reservedDate: day10 } })).status === 400);
  const rsv = await call('POST', '/reservations', { token: u2.token, body: { eventId: eventA1, reservedDate: day9 } });
  check('開催日は予約できる(201)', rsv.status === 201, rsv.json);
  await sched(eventA1, { closedDates: [day9, day10] });
  const rl = (await call('GET', '/reservations', { token: u2.token })).json.data as Json[];
  check('予約の後にお休みになった日は dayClosed=true', rl.some((r) => r.eventId === eventA1 && r.reservedDate === day9 && r.dayClosed === true), rl);
  check('開催日が残っていないイベントは一覧に出ない', !ids(await call('GET', `/events?keyword=${encodeURIComponent(run)}&limit=50`, { token: u2.token })).includes(eventA1));
  await sched(eventA1, { closedDates: [] });
  check('お休みを外すと予約は dayClosed=false に戻る', ((await call('GET', '/reservations', { token: u2.token })).json.data as Json[]).some((r) => r.eventId === eventA1 && r.dayClosed === false));
  const weekly = { mode: 'weekly', days: { sun: [{ open: '09:00', close: '18:00' }], mon: [], tue: [{ open: '10:00', close: '17:00' }], wed: [{ open: '10:00', close: '17:00' }], thu: [{ open: '10:00', close: '17:00' }], fri: [{ open: '10:00', close: '17:00' }], sat: [{ open: '09:00', close: '18:00' }] } };
  const hrs = await sched(eventA1, { hours: weekly });
  check('開催時間(曜日ごと)の変更は 200', hrs.status === 200 && hrs.json.data.hours.mode === 'weekly' && hrs.json.data.hours.days.mon.length === 0, hrs.json);
  check('期間を延ばす・前に移すのは 400(変更の申請へ)', (await sched(eventA1, { endDate: addDays(today, 20) })).status === 400 && (await sched(eventA1, { startDate: addDays(today, 8) })).status === 400);
  const shrink = await sched(eventA2, { endDate: day9 });
  check('期間を縮めるのは 200(掲載の最終日も縮む)', shrink.status === 200 && shrink.json.data.endDate === day9 && shrink.json.data.displayDeadline === day9, shrink.json);
  const locked = await sched(eventA1, { title: '書き換え', priceBand: 'free' });
  check('日程以外(タイトル・料金)は 409 で変わらない', locked.status === 409 && (await call('GET', `/events/${eventA1}`, { token: u2.token })).json.data.priceBand === 'upTo1000', locked.json);
  check('空の変更・不正な時間は 400', (await sched(eventA1, {})).status === 400 && (await sched(eventA1, { hours: { mode: 'daily', slots: [] } })).status === 400);

  section('他の事業者の掲載は触れない');
  const u3 = await x.guest();
  const s3 = await call('POST', '/submissions', { token: u3.token, body: { ...x.subBase, eventDraft: { ...x.draft, title: `${run} 事業者B`, imageKey: undefined } } });
  const apB = await call('POST', `/admin/submissions/${s3.json.data.submissionId}/approve`, { headers: adm, body: { businessName: `${run} 事業者B` } });
  check('別の申請者は別の事業者になる', apB.status === 200 && apB.json.data.businessCreated === true && apB.json.data.businessId !== businessA, apB.json);
  const eventB = apB.json.data.eventId as string;
  const listB = await call('GET', '/my-listings', { token: u3.token });
  check('事業者 B の一覧に事業者 A のイベントは出ない', ids(listB).join() === eventB, ids(listB));
  const attempts = [
    await sched(eventA1, { closedDates: [day9] }, u3.token),
    await call('POST', `/my-listings/${eventA1}/withdraw`, { token: u3.token }),
    await call('POST', `/my-listings/${eventA1}/requests`, { token: u3.token, body: { type: 'consult', message: '乗っ取り' } }),
    await sched('evt_sample01', { closedDates: [] }, u3.token),
    await sched('evt_sample02', { closedDates: [] }, u1.token),
    await sched('evt_nope', { closedDates: [] }, u1.token),
  ];
  check('他の事業者・AI収集・存在しないイベントへの操作はすべて同じ 404', attempts.every((r) => r.status === 404 && errCode(r) === 'NOT_FOUND'), attempts.map((r) => r.status));
  const stillA = (await call('GET', `/events/${eventA1}`, { token: u2.token })).json.data;
  check('事業者 A のイベントは変わっていない(公開のまま・お休みなし)', stillA?.closedDates.length === 0 && stillA.title.includes(run));
  check('事業者 B の連絡一覧に A の連絡は出ない', ((await call('GET', '/my-listings/requests', { token: u3.token })).json.data as Json[]).length === 0);

  section('運営への連絡(変更の申請・相談)');
  const req = (body: Json) => call('POST', `/my-listings/${eventA1}/requests`, { token: u1.token, body });
  const change = await req({ type: 'change', changes: { priceBand: 'free', title: `${run} 改名` }, message: '値下げしました' });
  check('変更の申請は 201 open、イベントはまだ変わらない', change.status === 201 && change.json.data.status === 'open' &&
    (await call('GET', `/events/${eventA1}`, { token: u2.token })).json.data.priceBand === 'upTo1000', change.json);
  check('変更の申請の不正(項目なし・未知の項目・相談の本文なし)は 400', (await req({ type: 'change', changes: {} })).status === 400 &&
    (await req({ type: 'change', changes: { ownerBusinessId: 'biz_x' } })).status === 400 && (await req({ type: 'consult' })).status === 400 && (await req({ type: 'x' })).status === 400);
  const consult = await req({ type: 'consult', message: '駐車場について相談したいです' });
  const openReqs = (await call('GET', '/admin/requests?status=open', { headers: adm })).json.data as Json[];
  check('相談は 201 で、変更の申請には入らず運営とのやりとりに入る', consult.status === 201 && consult.json.data.type === 'consult' && !!consult.json.data.threadId &&
    !openReqs.some((r) => r.type === 'consult') &&
    ((await call('GET', `/threads/${consult.json.data.threadId}/messages`, { token: u1.token })).json.data as Json[]).some((m) => m.kind === 'text' && m.body === '駐車場について相談したいです'), consult.json);
  check('GET /admin/requests に変更の申請が載る(キー無しは 403)', openReqs.some((r: Json) => r.requestId === change.json.data.requestId) &&
    (await call('GET', '/admin/requests')).status === 403);
  const change2 = await req({ type: 'change', changes: { locationName: '別の会場' } });
  const applied = await call('POST', `/admin/requests/${change.json.data.requestId}/approve`, { headers: adm, body: { note: '反映しました' } });
  const afterApply = (await call('GET', `/events/${eventA1}`, { token: u2.token })).json.data;
  check('運営が承認すると反映(applied)', applied.json.data?.status === 'applied' && afterApply.priceBand === 'free' && afterApply.title === `${run} 改名`, { applied: applied.json, afterApply });
  check('処理済みの連絡の再承認は 409', (await call('POST', `/admin/requests/${change.json.data.requestId}/approve`, { headers: adm, body: {} })).status === 409);
  const rejected = await call('POST', `/admin/requests/${change2.json.data.requestId}/reject`, { headers: adm, body: { note: 'お電話します' } });
  check('見送り(rejected)と運営のひとこと', rejected.json.data?.status === 'rejected' && rejected.json.data.operatorNote === 'お電話します');
  const myReq = (await call('GET', `/my-listings/requests?eventId=${eventA1}`, { token: u1.token })).json.data as Json[];
  check('掲載者は自分の連絡の状態を見られる', myReq.length === 2 && myReq.some((r) => r.status === 'applied') && myReq.some((r) => r.operatorNote === 'お電話します'), myReq);

  section('引き継ぎコード');
  const link = await call('POST', `/admin/businesses/${businessA}/link-codes`, { headers: adm });
  check('運営が引き継ぎコードを発行(LINK-XXXX-XXXX、72時間)', link.status === 201 && /^LINK-[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$/.test(link.json.data.code), link.json);
  const redeem = (token: string, code: string) => call('POST', '/business-links/redeem', { token, body: { code } });
  check('別の端末(u2)で入力すると事業者 A のメンバーになる', (await redeem(u2.token, ` ${String(link.json.data.code).toLowerCase()} `)).json.data?.isBusiness === true &&
    ids(await call('GET', '/my-listings', { token: u2.token })).includes(eventA1));
  const u4 = await x.guest();
  check('使ったコードはもう使えない(404)', errCode(await redeem(u4.token, link.json.data.code)) === 'NOT_FOUND');
  // 使用済みコードの入力も失敗に数える(ここまでで1回)。
  const fails = [];
  for (let i = 0; i < 4; i++) fails.push((await redeem(u4.token, 'LINK-AAAA-AAAA')).status);
  check('失敗が5回続くと 429 で受け付けない', fails.every((s) => s === 404) && (await redeem(u4.token, 'LINK-AAAA-AAAA')).status === 429, fails);
  const bizList = (await call('GET', '/admin/businesses', { headers: adm })).json.data as Json[];
  check('GET /admin/businesses: メンバーとイベントの一覧', bizList.some((b) => b.businessId === businessA && b.members.length === 2 && b.eventIds.includes(eventA1)), bizList.find((b) => b.businessId === businessA));
  check('運営がメンバーを外すと、その端末は事業者でなくなる', (await call('DELETE', `/admin/businesses/${businessA}/members/${u2.userId}`, { headers: adm })).status === 200 &&
    (await call('GET', '/me/business', { token: u2.token })).json.data.isBusiness === false && (await call('GET', '/my-listings', { token: u2.token })).status === 403);

  section('行動ログ(事業者の印)');
  const marker = `${run}-biz-log`;
  await call('POST', '/logs', { token: u1.token, body: { events: [{ eventType: 'app_open', payload: { eventId: marker } }] } });
  await call('POST', '/logs', { token: u2.token, body: { events: [{ eventType: 'app_open', payload: { eventId: `${marker}-guest` } }] } });
  const logs = Object.values(JSON.parse((await x.readTable('logs')) || '{}') as Record<string, Json>);
  check('事業者のログに isBusiness=true、一般のゲストには付かない', logs.some((l) => l.payload?.eventId === marker && l.isBusiness === true) &&
    logs.some((l) => l.payload?.eventId === `${marker}-guest` && !('isBusiness' in l)));

  section('開催日の決め方(隔週・日付指定)');
  const datesDraft = { ...x.draft, title: `${run} 指定日`, imageKey: undefined, startDate: addDays(today, 3), endDate: addDays(today, 20),
    recurrence: { type: 'dates', dates: [addDays(today, 5), addDays(today, 12), addDays(today, 19)] }, reservationRequired: false };
  const sd = await call('POST', '/submissions', { token: u1.token, body: { ...x.subBase, eventDraft: datesDraft } });
  const apd = await call('POST', `/admin/submissions/${sd.json.data.submissionId}/approve`, { headers: adm, body: {} });
  const ev = (await call('GET', `/events/${apd.json.data.eventId}`, { token: u2.token })).json.data;
  check('指定日の掲載は openDates・recurrence・reservationRequired を返す', ev?.recurrence?.type === 'dates' && ev.openDates.join() === datesDraft.recurrence.dates.join() && ev.reservationRequired === false, ev);
  check('開催日以外は予約できない / 開催日は予約できる', (await call('POST', '/reservations', { token: u2.token, body: { eventId: ev.eventId, reservedDate: addDays(today, 6) } })).status === 400 &&
    (await call('POST', '/reservations', { token: u2.token, body: { eventId: ev.eventId, reservedDate: addDays(today, 12) } })).status === 201);
  const toBi = await sched(ev.eventId, { recurrence: { type: 'biweekly', weekdays: ['sat'] } });
  check('掲載管理で決まりを隔週に変えると、開催日の一覧も作り直す', toBi.status === 200 && toBi.json.data.recurrence.type === 'biweekly' &&
    toBi.json.data.openDates.length > 0 && toBi.json.data.openDates.every((d: string) => new Date(`${d}T00:00:00Z`).getUTCDay() === 6), toBi.json);
  const shr = await sched(ev.eventId, { recurrence: { type: 'dates', dates: [addDays(today, 5)] }, endDate: addDays(today, 10) });
  check('期間を縮めて指定日を1日にできる', shr.status === 200 && shr.json.data.openDates.join() === addDays(today, 5), shr.json);
  check('決まりと期間だけで開催日が無い変更は 400', (await sched(ev.eventId, { recurrence: { type: 'weekly', weekdays: ['sun'] }, startDate: addDays(today, 5), endDate: addDays(today, 5) })).status === 400 ||
    new Date(`${addDays(today, 5)}T00:00:00Z`).getUTCDay() === 0);
  const allClosed = await sched(ev.eventId, { closedDates: [addDays(today, 5)] });
  check('お休みで残りの開催日を全部休みにするのは認める(一覧に出なくなる)', allClosed.status === 200 && allClosed.json.data.openDates.length === 0 &&
    !((await call('GET', `/events?keyword=${encodeURIComponent(`${run} 指定日`)}&limit=50`, { token: u2.token })).json.data as Json[]).some((e) => e.eventId === ev.eventId), allClosed.json);
  const rr = await call('POST', `/my-listings/${ev.eventId}/requests`, { token: u1.token, body: { type: 'change', changes: { reservationRequired: true } } });
  const ws = await call('POST', `/my-listings/${ev.eventId}/requests`, { token: u1.token, body: { type: 'change', changes: { websiteUrl: 'https://example.com/new' } } });
  check('ホームページは変更の申請で変えられる(不正な URL は 400)', ws.status === 201 && ws.json.data.changes.websiteUrl === 'https://example.com/new' &&
    (await call('POST', `/my-listings/${ev.eventId}/requests`, { token: u1.token, body: { type: 'change', changes: { websiteUrl: 'ftp://x' } } })).status === 400, ws.json);
  check('事前の予約の要否は変更の申請で変えられる', rr.status === 201 && rr.json.data.changes.reservationRequired === true, rr.json);

  section('掲載期間・取り下げ');
  const late = await call('POST', '/submissions', { token: u1.token, body: { ...x.subBase, eventDraft: { ...x.draft, title: `${run} 長期`, imageKey: undefined, startDate: addDays(today, 80), endDate: addDays(today, 120) } } });
  const apLate = await call('POST', `/admin/submissions/${late.json.data.submissionId}/approve`, { headers: adm, body: {} });
  check('終了日が掲載期間の上限を超える申請は、上限に合わせて承認', apLate.json.data?.endDateClamped === true && apLate.json.data.endDate === addDays(today, 90), apLate.json);
  const tooLate = await call('POST', '/submissions', { token: u1.token, body: { ...x.subBase, eventDraft: { ...x.draft, title: `${run} 遠い`, imageKey: undefined, startDate: addDays(today, 100), endDate: addDays(today, 101) } } });
  check('開始日が掲載期間の上限より後なら承認は 400', (await call('POST', `/admin/submissions/${tooLate.json.data.submissionId}/approve`, { headers: adm, body: {} })).status === 400);
  const wd = await call('POST', `/my-listings/${eventA2}/withdraw`, { token: u1.token });
  check('取り下げると非公開(公開側は 404、掲載管理には withdrawn で残る)', wd.json.data?.submissionStatus === 'withdrawn' &&
    (await call('GET', `/events/${eventA2}`, { token: u2.token })).status === 404 &&
    ((await call('GET', '/my-listings', { token: u1.token })).json.data as Json[]).some((e) => e.eventId === eventA2 && e.submissionStatus === 'withdrawn'));
  check('取り下げた掲載の日程は変更できない(409)', (await sched(eventA2, { closedDates: [] })).status === 409);
  const thr = ((await call('GET', '/me/threads', { token: u1.token })).json.data as Json[]).find((t) => t.eventId === eventA2);
  check('取り下げた掲載は、申請の履歴で「取り下げ」(withdrawn)になる', thr?.submissionStatus === 'withdrawn', thr);
}
