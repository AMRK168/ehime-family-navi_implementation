// 収集の検証ロジックを Gemini・外部通信なしで確認する(全ケース PASS で exit 0)。
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { stripStage, toApiRequest } from '../src/adapters/aws/lambdaApi.js';
import { createLocalTables } from '../src/adapters/local/fileTable.js';
import { createLocalRuntime } from '../src/adapters/local/localDeps.js';
import { handle } from '../src/core/router.js';
import { runCollection } from '../src/collector/collect.js';
import { CollectError } from '../src/collector/errors.js';
import { deterministicEventId } from '../src/collector/eventStore.js';
import { feedItemsToText, parseFeedItems, parseIcal } from '../src/collector/feedParser.js';
import { GeminiClient, parseGeminiEvents } from '../src/collector/gemini.js';
import { EVENT_RESPONSE_SCHEMA } from '../src/collector/geminiPrompt.js';
import { pickMatchingCoordinate } from '../src/collector/geocode.js';
import { htmlToText, MAX_TEXT_CHARS } from '../src/collector/htmlToText.js';
import { isPathAllowed, parseRobots } from '../src/collector/robots.js';
import type { CollectServices } from '../src/collector/services.js';
import { dedupeKey, sameEventTitle, titleCore, validateAll, validateExtracted } from '../src/collector/validate.js';
import { createPageFetcher } from '../src/collector/fetchPage.js';
import { isOpenDay, nextOpenDay, parseClosedDates, parseHours } from '../src/core/schedule.js';
import { expandPages, pageIntervalDays, selectDue } from '../src/core/sourcePriority.js';
import { normalizeLegacyDraft } from '../src/core/handlers/admin.js';
import { normalizePhone, phoneAppearsIn } from '../src/core/phone.js';
import { expandOpenDates, parseRecurrence, recurrenceLabel, requireOpenDates } from '../src/core/recurrence.js';
import type { EventDraft } from '../src/core/types.js';
import { runApproveGeocodeChecks } from './approveGeocodeChecks.js';
import { sanitizePayload } from '../src/core/sanitize.js';
import type { EventRecord, SourceSite } from '../src/core/types.js';
import { phoneDigitsIn, pickInquiryPhone } from '../src/collector/detailPhone.js';
import { saysCancelled, withoutCancelWords } from '../src/collector/cancelWords.js';
import { listLines, listStatus } from '../src/collector/sourceSweep.js';

const TODAY = '2026-11-09';
const base = { isEvent: true, eventType: 'festival', title: '秋まつり', startDate: '2026-11-20', endDate: '2026-11-21', locationName: '松山城', description: '家族で楽しむ秋のお祭り', confidence: 0.9 };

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

const reasonOf = (raw: unknown) => {
  const r = validateExtracted(raw, TODAY);
  return r.ok ? 'ok' : r.reason;
};

// ---------- 検証ロジック(backend_spec 8.5.7 ④) ----------
await check('正常: 必須項目が揃えば full', () => {
  const r = validateExtracted(base, TODAY);
  assert.ok(r.ok && r.event.completeness === 'full' && r.event.missingFields.length === 0);
});
await check('定例情報「県庁が空いている時間 月火水木金」は除外(isEvent=true でも)', () => {
  assert.equal(reasonOf({ ...base, title: '県庁が空いている時間 月火水木金' }), 'recurring_term');
});
await check('定例語(受付/窓口/毎週/随時/平日/営業/開館)を含むタイトルは除外', () => {
  for (const t of ['窓口受付のご案内', '毎週水曜の催し', '随時開催', '平日のみ', '営業のお知らせ', '開館のご案内']) {
    assert.equal(reasonOf({ ...base, title: t }), 'recurring_term', t);
  }
});
await check('説明文は定例語が2種類以上のときだけ除外(「受付」「所要時間」だけなら通す)', () => {
  assert.equal(reasonOf({ ...base, description: '平日は窓口でも受け付けます' }), 'recurring_term');
  assert.equal(reasonOf({ ...base, description: '受付は10時から。所要時間は30分です' }), 'ok');
});
await check('終了日が今日より前の過去イベントは除外 / 今日終了は残す', () => {
  assert.equal(reasonOf({ ...base, startDate: '2026-11-01', endDate: '2026-11-08' }), 'past');
  assert.equal(reasonOf({ ...base, startDate: '2026-11-01', endDate: '2026-11-09' }), 'ok');
});
await check('startDate が空・曖昧語・非実在日付・形式違いは除外', () => {
  for (const s of ['', '毎週水曜', '随時', '2026-02-30', '2026-13-01', '2026/11/20', '11月20日']) {
    assert.equal(reasonOf({ ...base, startDate: s }), 'invalid_start_date', s);
  }
});
await check('endDate が不正・startDate より前は除外 / 空なら startDate と同じ', () => {
  assert.equal(reasonOf({ ...base, endDate: '2026-11-31' }), 'invalid_end_date');
  assert.equal(reasonOf({ ...base, endDate: '2026-11-19' }), 'invalid_end_date');
  const r = validateExtracted({ ...base, endDate: '' }, TODAY);
  assert.ok(r.ok && r.event.endDate === '2026-11-20');
});
await check('確信度しきい値 0.6 未満は除外 / 0.6 は通す / 数値でなければ除外', () => {
  assert.equal(reasonOf({ ...base, confidence: 0.59 }), 'low_confidence');
  assert.equal(reasonOf({ ...base, confidence: 0.6 }), 'ok');
  assert.equal(reasonOf({ ...base, confidence: 'high' }), 'low_confidence');
  assert.equal(reasonOf({ ...base, confidence: undefined }), 'low_confidence');
});
await check('isEvent=false / eventType=not_an_event は除外', () => {
  assert.equal(reasonOf({ ...base, isEvent: false }), 'not_event');
  assert.equal(reasonOf({ ...base, eventType: 'not_an_event' }), 'not_event');
  assert.equal(reasonOf({ ...base, isEvent: 'true' }), 'not_event');
});
await check('タイトル無しは除外 / オブジェクトでない入力でも落ちない', () => {
  assert.equal(reasonOf({ ...base, title: '  ' }), 'missing_title');
  assert.equal(reasonOf(null), 'not_event');
  assert.equal(reasonOf('text'), 'not_event');
});
await check('locationName / description の欠落は partial + missingFields', () => {
  const noDesc = validateExtracted({ ...base, description: '' }, TODAY);
  assert.ok(noDesc.ok && noDesc.event.completeness === 'partial' && noDesc.event.missingFields.join() === 'description');
  const noBoth = validateExtracted({ ...base, locationName: '', description: undefined }, TODAY);
  assert.ok(noBoth.ok && noBoth.event.missingFields.join() === 'locationName,description');
  assert.ok(noBoth.ok && noBoth.event.locationName === null && noBoth.event.description === null);
});
await check('説明は120字に切り詰める / 未知の eventType は other', () => {
  const r = validateExtracted({ ...base, description: 'あ'.repeat(300), eventType: 'weird' }, TODAY);
  assert.ok(r.ok && r.event.description?.length === 120 && r.event.category === 'other');
});
await check('同一回答内の title+startDate 重複(全角半角・大小文字・空白差)は1件にまとめる', () => {
  const { accepted, rejected } = validateAll(
    [base, { ...base, title: '秋 まつり' }, { ...base, title: 'ＡＢＣ' }, { ...base, title: 'abc' }, { ...base, startDate: '2026-11-22', endDate: '2026-11-22' }, { ...base, isEvent: false }],
    TODAY,
  );
  assert.equal(accepted.length, 3);
  assert.equal(rejected.length, 1);
});
await check('重複判定: 括弧・引用符・丸括弧の補足・告知の語尾(「の開催について」など)の違いは同じイベントとみなす', () => {
  const same = (a: string, b: string) => assert.equal(dedupeKey(a, '2026-12-05'), dedupeKey(b, '2026-12-05'), `${a} / ${b}`);
  // 実例(2026-12-03): モデルを変えたら同じ催しの名前の付け方が変わった。
  same('『 ＪＡえひめ未来 農業まつり２０２６ 』 の開催について', 'JAえひめ未来 農業まつり2026');
  same('広瀬歴史記念館特別企画展の開催について', '広瀬歴史記念館特別企画展');
  same("UWAJIMA SIDE CREATOR’S EXHIBITION", "UWAJIMA SIDE CREATOR'S EXHIBITION");
  same('親子工作教室のお知らせ', '「親子工作教室」');
  same('蔡翰平（さい かんぺい）ピアノリサイタル', '蔡翰平ピアノリサイタル');
  same('技能ひろば（宇和島産業技術専門校）', '技能ひろば');
  // 別の催し・別の日は別のまま。語尾だけの名前は空にしない。
  assert.notEqual(dedupeKey('宇和島アートデザインウィーク SIDE B', '2026-12-05'), dedupeKey('宇和島アートデザインウィーク EXTRA', '2026-12-05'));
  assert.notEqual(dedupeKey('せとうちみなとマルシェ', '2026-12-13'), dedupeKey('せとうちみなとマルシェ', '2026-12-27'));
  assert.equal(dedupeKey('について', '2026-12-05'), 'について|2026-12-05');
  assert.equal(dedupeKey('(仮称)', '2026-12-05'), '(仮称)|2026-12-05');
});

// ---------- 本文化・フィード・robots・位置情報 ----------
await check('htmlToText: script/style/nav/header/footer/aside/form を除去し空白を圧縮', () => {
  const html = `<html><head><style>.a{}</style><script>alert(1)</script></head><body>
    <header>サイトヘッダー</header><nav>メニュー</nav><aside>広告</aside>
    <main><h1>おまつり</h1><p>11月20日&nbsp;&amp;   21日</p><p>松山城<b>公園</b></p><a href="/detail/1">詳細</a></main>
    <form>検索フォーム</form><footer>フッター</footer></body></html>`;
  const text = htmlToText(html, 'https://example.com/list');
  for (const bad of ['サイトヘッダー', 'メニュー', '広告', '検索フォーム', 'フッター', 'alert', '.a{}', '<']) assert.ok(!text.includes(bad), `残っている: ${bad}`);
  assert.ok(text.includes('おまつり') && text.includes('11月20日 & 21日') && text.includes('松山城公園'));
  assert.ok(text.includes('詳細 [https://example.com/detail/1]'));
});
await check('htmlToText: 本文の開始行(「本文」)より前の共通メニューを捨て、MAX_TEXT_CHARS に切り詰める', () => {
  const menu = Array.from({ length: 800 }, (_, i) => `<a href="/m/${i}">メニュー${i}</a>`).join('<br>');
  const withMenu = `<title>カレンダー</title><div>${menu}</div><h2>本文</h2><p>${'イベントの案内です。11月20日に開催します。'.repeat(30)}</p>`;
  const text = htmlToText(withMenu, 'https://example.com/');
  assert.ok(text.startsWith('カレンダー') && text.includes('11月20日に開催'), '先頭のタイトルか本文が無い');
  assert.ok(!text.includes('メニュー5'), '本文の前のメニューが残っている');
  assert.ok(htmlToText(`<p>本文</p><p>短い</p>`).includes('短い'), '本文が少ないときは前を捨てない');
  assert.ok(htmlToText(`<p>${'メニュー'.repeat(100)}</p><p>本文</p><p>短い</p>`).includes('メニュー'), '本文が300文字未満なら前を捨てない');
  assert.equal(htmlToText(`<p>${'あ'.repeat(30000)}</p>`).length, MAX_TEXT_CHARS);
});
await check('iCal: VEVENT を直接イベント化(終日DTENDは排他的、UTCはJST換算、折り返し・エスケープ、RRULEは除外)', () => {
  const ics = [
    'BEGIN:VCALENDAR', 'BEGIN:VEVENT', 'SUMMARY:親子 工作\\, 教室', 'DTSTART;VALUE=DATE:20261120', 'DTEND;VALUE=DATE:20261122',
    'LOCATION:松山城', 'DESCRIPTION:長い説明の1行目', ' の続き\\nです', 'URL:https://example.com/e/1', 'END:VEVENT',
    'BEGIN:VEVENT', 'SUMMARY:夜のイベント', 'DTSTART:20261120T150000Z', 'DTEND:20261120T170000Z', 'END:VEVENT',
    'BEGIN:VEVENT', 'SUMMARY:毎週の集まり', 'DTSTART:20261101', 'RRULE:FREQ=WEEKLY', 'END:VEVENT', 'END:VCALENDAR',
  ].join('\r\n');
  const { events, recurringSkipped } = parseIcal(ics);
  assert.equal(recurringSkipped, 1);
  assert.equal(events.length, 2);
  assert.deepEqual([events[0]?.title, events[0]?.startDate, events[0]?.endDate], ['親子 工作, 教室', '2026-11-20', '2026-11-21']);
  assert.ok(events[0]?.description?.includes('続き'));
  assert.equal(events[0]?.sourceDetailUrl, 'https://example.com/e/1');
  assert.deepEqual([events[1]?.startDate, events[1]?.endDate], ['2026-11-21', '2026-11-21']);
  assert.equal(validateAll(events, TODAY).accepted.length, 2);
});
await check('RSS/Atom: item/entry を本文化(URLを残す)', () => {
  const rss = '<rss><channel><item><title><![CDATA[秋まつり]]></title><link>https://example.com/a</link><pubDate>Mon, 09 Nov 2026</pubDate><description>&lt;p&gt;11/20 開催&lt;/p&gt;</description></item></channel></rss>';
  const atom = '<feed><entry><title>冬の会</title><link rel="alternate" href="https://example.com/b"/><updated>2026-11-09T00:00:00Z</updated><summary>12/1 開催</summary></entry></feed>';
  const text = feedItemsToText([...parseFeedItems(rss), ...parseFeedItems(atom)]);
  for (const s of ['秋まつり', '[https://example.com/a]', '11/20 開催', '冬の会', '[https://example.com/b]']) assert.ok(text.includes(s), s);
  assert.ok(!text.includes('<p>'));
});
await check('robots.txt: Disallow/Allow/ワイルドカード/$、専用グループを優先', () => {
  const txt = 'User-agent: *\nDisallow: /private/\nDisallow: /*.pdf$\nAllow: /private/open/\n\nUser-agent: EventCollector\nDisallow: /events/secret\n';
  const star = parseRobots(txt.split('User-agent: EventCollector')[0] as string, 'EventCollector');
  assert.equal(isPathAllowed(star, '/private/a'), false);
  assert.equal(isPathAllowed(star, '/private/open/a'), true);
  assert.equal(isPathAllowed(star, '/docs/a.pdf'), false);
  assert.equal(isPathAllowed(star, '/docs/a.pdf?x=1'), true);
  assert.equal(isPathAllowed(star, '/events/list'), true);
  const own = parseRobots(txt, 'EventCollector');
  assert.equal(isPathAllowed(own, '/events/secret/1'), false);
  assert.equal(isPathAllowed(own, '/private/a'), true);
  assert.equal(isPathAllowed(parseRobots('User-agent: *\nDisallow: /\n', 'EventCollector'), '/x'), false);
});
await check('開催日: 期間内・定休日(曜日ごと)・お休みの日で判定し、次の開催日を返す', () => {
  // 2026-12-07 は月曜。月曜定休、12/9(水)は臨時のお休み。
  const slot = [{ open: '10:00', close: '17:00' }];
  const e = { startDate: '2026-12-06', endDate: '2026-12-13', closedDates: ['2026-12-09'],
    hours: { mode: 'weekly' as const, days: { sun: slot, mon: [], tue: slot, wed: slot, thu: slot, fri: slot, sat: slot } } };
  assert.equal(isOpenDay(e, '2026-12-06'), true);
  assert.equal(isOpenDay(e, '2026-12-07'), false, '月曜定休');
  assert.equal(isOpenDay(e, '2026-12-09'), false, 'お休みの日');
  assert.equal(isOpenDay(e, '2026-12-14'), false, '期間外');
  assert.equal(nextOpenDay(e, '2026-12-07'), '2026-12-08');
  assert.equal(nextOpenDay(e, '2026-12-09'), '2026-12-10');
  assert.equal(nextOpenDay(e, '2026-12-14'), null);
  assert.equal(nextOpenDay({ ...e, closedDates: ['2026-12-08', '2026-12-09', '2026-12-10', '2026-12-11', '2026-12-12', '2026-12-13'] }, '2026-12-07'), null, 'お休みで開催日が無い');
  assert.equal(isOpenDay({ startDate: '2026-12-06', endDate: '2026-12-06' }, '2026-12-06'), true, '時間未定は期間内なら開催日');
  assert.throws(() => parseHours({ mode: 'daily', slots: [{ open: '10:00', close: '09:00' }] }));
  assert.deepEqual(parseClosedDates(['2026-12-09', '2026-12-08', '2026-12-09'], '2026-12-06', '2026-12-13'), ['2026-12-08', '2026-12-09']);
});
await check('旧い申請画面の申請(日時・料金なし)は、日付と「毎日同じ時間」・料金不明に直して承認できる', () => {
  const legacy = { title: 't', startDate: '2026-12-10T01:00:00.000Z', endDate: '2026-12-12T06:30:00.000Z', locationName: 'l', description: 'd', imageKey: null } as unknown as EventDraft;
  const d = normalizeLegacyDraft(legacy);
  assert.deepEqual([d.startDate, d.endDate, d.priceBand, d.hours, d.closedDates], ['2026-12-10', '2026-12-12', 'unknown', { mode: 'daily', slots: [{ open: '10:00', close: '15:30' }] }, []]);
  const sameTime = normalizeLegacyDraft({ ...legacy, endDate: '2026-12-10T01:00:00.000Z' } as EventDraft);
  assert.deepEqual([sameTime.endDate, sameTime.hours.mode], ['2026-12-10', 'unknown'], '終了=開始(旧画面で終了を空欄)なら時間未定');
});
await check('開催日の決め方: 隔週・毎月第n曜日・日付指定・毎週を開催日の一覧に展開する', () => {
  const base = { startDate: '2026-12-01', endDate: '2027-01-31', hours: { mode: 'daily' as const, slots: [{ open: '10:00', close: '12:00' }] }, closedDates: [] as string[] };
  // 2026-12-05 は土曜。開始日 12/1(火)の週(11/30 月曜はじまり)から2週ごと → 12/5, 12/19, 1/2, 1/16, 1/30。
  assert.deepEqual(expandOpenDates({ ...base, recurrence: parseRecurrence({ type: 'biweekly', weekdays: ['sat'] }, base.startDate, base.endDate) }),
    ['2026-12-05', '2026-12-19', '2027-01-02', '2027-01-16', '2027-01-30']);
  assert.deepEqual(expandOpenDates({ ...base, recurrence: { type: 'monthly', weeks: [2, 4], weekdays: ['sat'] } }), ['2026-12-12', '2026-12-26', '2027-01-09', '2027-01-23']);
  assert.deepEqual(expandOpenDates({ ...base, recurrence: { type: 'weekly', weekdays: ['sat', 'sun'] }, endDate: '2026-12-13' }), ['2026-12-05', '2026-12-06', '2026-12-12', '2026-12-13']);
  assert.deepEqual(expandOpenDates({ ...base, recurrence: { type: 'dates', dates: ['2026-12-06', '2026-12-20'] }, closedDates: ['2026-12-20'] }), ['2026-12-06'], 'お休みの日は除く');
  const weeklyHours = { mode: 'weekly' as const, days: { sun: [], mon: [], tue: [], wed: [], thu: [], fri: [], sat: [{ open: '10:00', close: '12:00' }] } };
  assert.deepEqual(expandOpenDates({ ...base, endDate: '2026-12-13', hours: weeklyHours, recurrence: { type: 'daily' } }), ['2026-12-05', '2026-12-12'], '曜日ごとの時間が無い曜日は除く');
  assert.throws(() => requireOpenDates({ ...base, endDate: '2026-12-04', recurrence: { type: 'weekly', weekdays: ['sat'] } }), '開催日が無い');
  assert.throws(() => parseRecurrence({ type: 'dates', dates: ['2027-02-01'] }, base.startDate, base.endDate), '期間外の日付');
  assert.throws(() => parseRecurrence({ type: 'monthly', weeks: [6], weekdays: ['sat'] }, base.startDate, base.endDate));
  assert.throws(() => parseRecurrence({ type: 'weekly', weekdays: [] }, base.startDate, base.endDate));
  assert.equal(recurrenceLabel({ type: 'monthly', weeks: [2, 4], weekdays: ['sat'] }), '毎月第2・第4土曜');
  assert.equal(recurrenceLabel({ type: 'biweekly', weekdays: ['sun', 'sat'] }), '隔週土・日曜');
  // 開催日の一覧を持つイベントは、一覧だけで判定する。
  const e = { startDate: '2026-12-01', endDate: '2027-01-31', openDates: ['2026-12-05', '2026-12-19'], closedDates: [] as string[] };
  assert.equal(isOpenDay(e, '2026-12-12'), false);
  assert.equal(nextOpenDay(e, '2026-12-06'), '2026-12-19');
});
await check('電話番号: 形を整え、本文に書かれている番号だけ採用する', () => {
  assert.equal(normalizePhone('０８９－９４８－６６８８'), '089-948-6688');
  assert.equal(normalizePhone('089 (948) 6688'), '089-948-6688');
  assert.equal(normalizePhone('0120-123-456'), '0120-123-456');
  assert.equal(normalizePhone('090-1234-5678'), '090-1234-5678');
  for (const bad of ['', '948-6688', '89-948-6688', '089-948-66889999', 'お問い合わせ', '+81-89-948-6688']) assert.equal(normalizePhone(bad), null, bad);
  assert.equal(phoneAppearsIn('089-948-6688', '問い合わせ 089(948)6688 まで'), true);
  assert.equal(phoneAppearsIn('089-948-6688', '問い合わせ ０８９－９４８－６６８８'), true);
  assert.equal(phoneAppearsIn('089-948-6688', '問い合わせ 089-948-6600'), false, 'AI が作った番号');
  const r = validateExtracted({ ...base, contactPhone: '089-948-6688' }, TODAY);
  assert.ok(r.ok && r.event.contactPhone === '089-948-6688');
  const r2 = validateExtracted({ ...base, contactPhone: '内線123' }, TODAY);
  assert.ok(r2.ok && r2.event.contactPhone === null, '番号の形でなければ捨てる(イベント自体は残す)');
});
await check('ページ取得: 本文の受信中の時間切れは「取得の失敗」(fetch)として返す', async () => {
  // 実例(2026-12-03): 宇和島市で本文の受信中に時間切れになり、段階が「保存の失敗」(save)と誤って記録された。
  const slowBody = (async (input: string | URL | Request) => {
    if (String(input).endsWith('/robots.txt')) return new Response('', { status: 404 });
    return { ok: true, status: 200, url: String(input), headers: new Headers(), arrayBuffer: () => Promise.reject(new DOMException('The operation was aborted due to timeout', 'TimeoutError')) } as unknown as Response;
  }) as typeof fetch;
  await assert.rejects(createPageFetcher('ua', slowBody)('https://example.com/calendar/'), (e: unknown) => e instanceof CollectError && e.stage === 'fetch');
});
await check('国土地理院の結果: 住所として場所の文字列に一致し、市町村より細かく、愛媛県内のものだけ採用', () => {
  const f = (title: string, lng: number, lat: number) => ({ properties: { title }, geometry: { coordinates: [lng, lat] } });
  // 実測(2026-11-11): 施設名は「愛媛県」だけに一致し、県庁の座標が返る。
  assert.equal(pickMatchingCoordinate([f('愛媛県', 132.765686, 33.84164)], '広瀬歴史記念館'), null, '県庁の座標を採用してしまった');
  assert.equal(pickMatchingCoordinate([f('愛媛県松山市', 132.76564, 33.839165)], '松山城'), null, '市の中心を施設の位置にしてしまった');
  assert.equal(pickMatchingCoordinate([f('愛媛県鬼北町', 132.684097, 33.255871)], '鬼北町展示交流施設アエレールきほく'), null);
  assert.equal(pickMatchingCoordinate([f('愛媛県新居浜市中筋町', 133.305466, 33.926579)], '新居浜市中心部'), null, 'あいまい一致で別の町名に流れた');
  assert.deepEqual(pickMatchingCoordinate([f('愛媛県松山市丸之内', 132.7656, 33.8391)], '愛媛県松山市丸之内1番地'), { lat: 33.8391, lng: 132.7656, source: 'gsi' });
  assert.deepEqual(pickMatchingCoordinate([f('愛媛県松山市丸之内', 132.7656, 33.8391)], '松山市 丸之内'), { lat: 33.8391, lng: 132.7656, source: 'gsi' }, '空白の違いで落とした');
  assert.equal(pickMatchingCoordinate([f('東京都千代田区丸の内', 139.76, 35.68)], '東京都千代田区丸の内'), null, '愛媛県外を採用した');
  assert.deepEqual(pickMatchingCoordinate([f('愛媛県', 132.7, 33.8), f('愛媛県松山市丸之内', 132.7656, 33.8391)], '松山市丸之内'), { lat: 33.8391, lng: 132.7656, source: 'gsi' }, '後ろの結果を見ていない');
  assert.equal(pickMatchingCoordinate([], '松山市丸之内'), null);
  assert.equal(pickMatchingCoordinate('error', '松山市丸之内'), null);
});await check('eventId は決定的: evt_ + sha1(siteId|title|startDate) の先頭12桁', () => {
  const id = deterministicEventId('site_a', '秋まつり', '2026-11-20');
  assert.match(id, /^evt_[0-9a-f]{12}$/);
  assert.equal(id, deterministicEventId('site_a', '秋まつり', '2026-11-20'));
  assert.notEqual(id, deterministicEventId('site_b', '秋まつり', '2026-11-20'));
});

// ---------- Gemini クライアント(fetch を差し替えて通信なしで確認) ----------
const okBody = (events: unknown[]) => ({ candidates: [{ content: { parts: [{ text: JSON.stringify({ events }) }] }, finishReason: 'STOP' }] });
function fakeFetch(statuses: number[], seen: { url: string; init: RequestInit }[] = []): typeof fetch {
  let i = 0;
  return (async (url: string, init: RequestInit) => {
    seen.push({ url, init });
    const status = statuses[Math.min(i++, statuses.length - 1)] as number;
    return new Response(status === 200 ? JSON.stringify(okBody([base])) : 'error', { status });
  }) as unknown as typeof fetch;
}
const gemini = (statuses: number[], seen?: { url: string; init: RequestInit }[]) =>
  new GeminiClient({ apiKey: 'k', model: 'm', fetchImpl: fakeFetch(statuses, seen), sleep: async () => undefined });

await check('Gemini: リクエスト形式(ヘッダ・JSON出力・temperature 0・大文字type)', async () => {
  const seen: { url: string; init: RequestInit }[] = [];
  const events = await gemini([200], seen).extractEvents('本文', { today: TODAY, siteName: 's' });
  assert.equal(events.length, 1);
  assert.ok(seen[0]?.url.endsWith('/models/m:generateContent'));
  assert.equal((seen[0]?.init.headers as Record<string, string>)['x-goog-api-key'], 'k');
  const sent = JSON.parse(seen[0]?.init.body as string);
  assert.equal(sent.generationConfig.temperature, 0);
  assert.equal(sent.generationConfig.responseMimeType, 'application/json');
  assert.equal(sent.generationConfig.responseSchema.type, 'OBJECT');
  assert.equal(sent.generationConfig.responseSchema.properties.events.items.properties.confidence.type, 'NUMBER');
  const prompt = sent.contents[0].parts[0].text as string;
  for (const s of [TODAY, '0件でよい', '県庁が空いている時間', '120字以内', '過去のイベント']) assert.ok(prompt.includes(s), s);
  assert.deepEqual(EVENT_RESPONSE_SCHEMA.required, ['events']);
});
await check('Gemini: 5xx は最大2回リトライ(計3回)で成功すれば結果を返す', async () => {
  const client = gemini([503, 502, 200]);
  assert.equal((await client.extractEvents('t', { today: TODAY, siteName: 's' })).length, 1);
  assert.equal(client.calls, 3);
});
await check('Gemini: 5xx がリトライしても続けばエラー(呼び出し3回) / 400 はリトライしない', async () => {
  const a = gemini([503]);
  await assert.rejects(a.extractEvents('t', { today: TODAY, siteName: 's' }), /HTTP 503/);
  assert.equal(a.calls, 3);
  const b = gemini([400]);
  await assert.rejects(b.extractEvents('t', { today: TODAY, siteName: 's' }), /HTTP 400/);
  assert.equal(b.calls, 1);
});
await check('Gemini: 応答のパース失敗は握りつぶさず理由を残す', () => {
  assert.throws(() => parseGeminiEvents({}), /candidates/);
  assert.throws(() => parseGeminiEvents({ candidates: [{ finishReason: 'SAFETY' }] }), /SAFETY/);
  assert.throws(() => parseGeminiEvents({ candidates: [{ content: { parts: [{ text: '{"events":[' }] }, finishReason: 'MAX_TOKENS' }] }), /MAX_TOKENS/);
  assert.throws(() => parseGeminiEvents({ candidates: [{ content: { parts: [{ text: '{"items":[]}' }] } }] }), /events 配列/);
  assert.deepEqual(parseGeminiEvents(okBody([])), []);
});

// ---------- 収集フロー全体(外部通信なし) ----------
await check('runCollection: 許諾なしは実行せず失敗 / iCalは直接保存 / 同一内容はスキップ / 失敗は理由つきで継続', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-collect-'));
  try {
    const tables = createLocalTables(dir);
    const mk = (siteId: string, over: Partial<SourceSite>): SourceSite => ({
      siteId, name: siteId, url: `https://example.com/${siteId}`, fetchType: 'feed', permissionType: 'public', permissionNote: '',
      enabled: true, lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: `2026-11-0${siteId.length}T00:00:00Z`, ...over,
    });
    await tables.sourceSites.put(mk('s1', { permissionType: undefined as never }));
    await tables.sourceSites.put(mk('s22', {}));
    await tables.sourceSites.put(mk('s333', { fetchType: 'html' }));
    await tables.sourceSites.put(mk('s4444', { enabled: false }));
    let clock = new Date('2026-11-09T03:00:00Z');
    const fetched: string[] = [];
    const ics = 'BEGIN:VCALENDAR\nBEGIN:VEVENT\nSUMMARY:秋まつり\nDTSTART;VALUE=DATE:20261120\nLOCATION:松山城\nDESCRIPTION:家族向け\nEND:VEVENT\nBEGIN:VEVENT\nSUMMARY:過去の会\nDTSTART;VALUE=DATE:20260101\nEND:VEVENT\nEND:VCALENDAR';
    const services: CollectServices = {
      fetchPage: async (url) => {
        fetched.push(url);
        return { url, contentType: '', body: url.endsWith('s22') ? ics : '<p>本文</p>' };
      },
      extract: async () => { throw new CollectError('extract', 'Gemini応答のJSON解析に失敗: テスト用'); },
      geocode: async (name) => (name === '松山城' ? { lat: 33.84, lng: 132.76 } : null),
      geminiCalls: () => 0,
      now: () => clock,
      dailyBudget: 1000,
      setCallLimit: () => undefined,
      maxRunMs: 60 * 60 * 1000,
    };

    const run1 = await runCollection(tables, services);
    assert.deepEqual([run1.sitesProcessed, run1.sitesSucceeded, run1.sitesFailed, run1.eventsAdded], [3, 1, 2, 1]);
    assert.ok(!fetched.some((u) => u.endsWith('s1')), '許諾区分のないサイトを取得してしまった');
    assert.ok(!fetched.some((u) => u.endsWith('s4444')), '無効サイトを取得してしまった');
    assert.deepEqual(run1.failures.map((f) => f.stage).sort(), ['extract', 'permission']);
    assert.ok(run1.failures.find((f) => f.stage === 'extract')?.reason.includes('JSON解析'));

    const [event] = await tables.events.scan();
    assert.equal(event?.eventId, deterministicEventId('s22', '秋まつり', '2026-11-20'));
    assert.deepEqual([event?.source, event?.sourceSiteId, event?.sourceUrl, event?.completeness, event?.displayDeadline],
      ['ai_collected', 's22', 'https://example.com/s22', 'full', '2026-11-20']);
    assert.deepEqual([event?.latitude, event?.longitude], [33.84, 132.76]);
    const site = await tables.sourceSites.get('s22');
    assert.equal(site?.lastResult?.status, 'success');
    assert.ok(site?.lastResult?.reason?.includes('past×1'), '除外理由の内訳が lastResult に残っていない');
    assert.ok(site?.lastContentHash);

    // 優先度の既定は standard(7日に1回)。8日後なら再び対象になり、内容が同じなら AI を呼ばずにスキップする。
    clock = new Date('2026-11-17T03:00:00Z');
    const run2 = await runCollection(tables, services);
    assert.equal(run2.eventsAdded + run2.eventsUpdated, 0);
    assert.equal((await tables.sourceSites.get('s22'))?.lastResult?.status, 'skipped_unchanged');
    assert.equal((await tables.events.scan())[0]?.createdAt, event?.createdAt);
    assert.equal((await tables.collectionRuns.scan()).length, 2);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

await check('詳細ページの電話: 問合先・申込先の番号を選び、代表・FAX・一覧のページにもある番号・裸の番号は使わない', () => {
  // 実際の宇和島市・西条市・今治市・鬼北町の詳細ページの形(2026-12-16)
  const uwajima = '問合先\n吉田三間商工会 三間支所 0895-58-2256\nこのページについて\n〒798-8601 愛媛県宇和島市曙町1番地\nTel:0895-24-1111(代表)';
  assert.equal(pickInquiryPhone(uwajima), '0895-58-2256');
  const saijo = 'このページに関するお問い合わせ\n観光振興係\n〒793-8601愛媛県西条市明屋敷164番地 西条市庁舎新館2階\nTel:0897-52-1690\nFax:0897-52-1200\n西条市役所\nTel:0897-56-5151(代表)Fax:0897-52-1200';
  assert.equal(pickInquiryPhone(saijo), '0897-52-1690');
  assert.equal(pickInquiryPhone('お問い合わせ\n七福タオル本社\n0898-36-6020(受付時間 9:00〜17:00)'), '0898-36-6020');
  assert.equal(pickInquiryPhone('問合先\nさくらサーカスキャンディ愛媛公演事務局\n050-1793-6363'), '050-1793-6363');
  // 一覧のページにもある番号(サイト共通)は使わない
  const kihoku = '企画振興課\n〒798-1395愛媛県北宇和郡鬼北町大字近永800番地1\nTel:0895-45-1111\nFax:0895-45-1119\n電話番号:0895-49-6800(ピカラ光電話)';
  const listPhones = phoneDigitsIn('Tel:0895-45-1111 電話番号:0895-49-6800 Fax番号:0895-45-1119');
  assert.equal(pickInquiryPhone(kihoku, listPhones), null);
  assert.equal(pickInquiryPhone('Fax:0895-45-1119'), null);
  assert.equal(pickInquiryPhone('Tel/Fax:0895-58-1133'), '0895-58-1133');
  assert.equal(pickInquiryPhone('Tel:0895-24-1111(代表)'), null);
  assert.equal(pickInquiryPhone('参加者 0895-11-2222 名'), null, '見出しも Tel も無い番号を使ってしまった');
  assert.equal(pickInquiryPhone('問合せ 電話 089-948-66'), null, '桁の足りない番号を使ってしまった');
});

await check('同じ催しの名前: 揃えて同じか、一方が他方を含む(5文字以上)', () => {
  assert.ok(sameEventTitle('第9回えひめ宇和島みかんフェア', 'あ・ら・伊達な道の駅（宮城県大崎市）『第9回えひめ宇和島みかんフェア』'));
  assert.ok(sameEventTitle('ピップスおはなし会', '【図書館】ピップスおはなし会'));
  assert.ok(sameEventTitle('イルミネーション開催のご案内', 'イルミネーション開催'));
  assert.ok(sameEventTitle('アエレールきほく「広見中学校文化祭移動展」', '広見中学校文化祭移動展'));
  assert.ok(!sameEventTitle('お茶会', '秋のお茶会と音楽会'), '短い名前で別の催しをまとめてしまった');
  assert.ok(!sameEventTitle('秋まつり', '冬まつり'));
});

await check('runCollection: 同じサイトの同じ催し(開始日・名前の揺れ)は1件に更新し、古い重複は非公開に / 詳細ページの問合先の電話を付ける', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-collect-dup-'));
  try {
    const tables = createLocalTables(dir);
    const site: SourceSite = {
      siteId: 'sd', name: '宇和島市 イベントカレンダー', url: 'https://example.jp/cal', fetchType: 'html', permissionType: 'public', permissionNote: '',
      enabled: true, lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: '2026-11-01T00:00:00Z',
    };
    await tables.sourceSites.put(site);
    const old = (eventId: string, title: string, startDate: string, endDate: string, updatedAt: string): EventRecord => ({
      eventId, title, description: null, locationName: null, latitude: null, longitude: null, startDate, endDate, category: 'other',
      imageKey: null, imageUrl: null, source: 'ai_collected', sourceSiteId: 'sd', sourceUrl: 'https://example.jp/cal', displayDeadline: endDate,
      completeness: 'partial', missingFields: [], createdAt: updatedAt, updatedAt,
    });
    // 以前の収集で、開催中の展示の開始日が「その日」になって2件できていた
    await tables.events.put(old('evt_a', 'キャンディサーカス愛媛公演', '2026-12-09', '2027-02-21', '2026-12-08T00:00:00Z'));
    await tables.events.put(old('evt_b', 'キャンディサーカス愛媛公演', '2026-12-12', '2027-02-21', '2026-12-11T00:00:00Z'));
    await tables.events.put(old('evt_c', '冬の花火', '2026-11-22', '2026-11-22', '2026-12-01T00:00:00Z'));
    await tables.events.put({ ...old('evt_other', 'キャンディサーカス愛媛公演', '2026-12-12', '2027-02-21', '2026-12-11T00:00:00Z'), sourceSiteId: 'zz' });
    const list = '本文\nキャンディサーカス愛媛公演 [https://example.jp/circus.html]\n2026年11月28日から2027年2月21日\nイルミネーション [https://example.jp/illumi.html]\nTel:0895-24-1111(代表)';
    const pages: Record<string, string> = {
      'https://example.jp/cal': `<p>${list.replace(/\n/g, '</p><p>')}</p>`,
      'https://example.jp/circus.html': '<p>問合先</p><p>さくらサーカスキャンディ愛媛公演事務局</p><p>050-1793-6363</p><p>Tel:0895-24-1111(代表)</p>',
      'https://example.jp/illumi.html': '<p>このページについて</p><p>Tel:0895-24-1111(代表)</p>',
    };
    const fetched: string[] = [];
    const ev = (title: string, startDate: string, endDate: string, url: string) =>
      ({ isEvent: true, eventType: 'other', title, startDate, endDate, locationName: '', description: '', confidence: 0.9, sourceDetailUrl: url, contactPhone: '' });
    const services: CollectServices = {
      fetchPage: async (url) => {
        fetched.push(url);
        return { url, contentType: 'text/html', body: pages[url] ?? '' };
      },
      extract: async () => [
        ev('キャンディサーカス愛媛公演', '2026-11-28', '2027-02-21', 'https://example.jp/circus.html'),
        // 1日だけの催しは、同じ名前の期間の催しとまとめない
        ev('冬の花火(打ち上げ)', '2026-11-22', '2026-11-22', 'https://example.jp/illumi.html'),
      ],
      geocode: async () => null,
      geminiCalls: () => 1,
      now: () => new Date('2026-11-20T03:00:00Z'),
      dailyBudget: 1000,
      setCallLimit: () => undefined,
      maxRunMs: 60 * 60 * 1000,
    };
    const run = await runCollection(tables, services);
    assert.deepEqual([run.eventsAdded, run.eventsUpdated], [0, 2]);
    const byId = new Map((await tables.events.scan()).map((e) => [e.eventId, e]));
    // 最後に更新した evt_b を更新し、evt_a は evt_b の重複として非公開。別のサイトの同じ名前は触らない
    assert.equal(byId.get('evt_b')?.startDate, '2026-11-28');
    assert.equal(byId.get('evt_a')?.duplicateOf, 'evt_b');
    assert.equal(byId.get('evt_other')?.duplicateOf, undefined);
    assert.equal(byId.get('evt_c')?.duplicateOf, undefined);
    assert.equal(byId.get('evt_b')?.contactPhone, '050-1793-6363');
    assert.ok(byId.get('evt_b')?.detailCheckedAt);
    assert.equal(byId.get('evt_c')?.contactPhone, undefined, '代表番号を付けてしまった');
    assert.equal((await tables.sourceSites.get('sd'))?.lastResult?.duplicatesHidden, 1);
    assert.deepEqual((await tables.sourceSites.get('sd'))?.lastResult?.detailPages, { fetched: 2, phones: 1 });

    // 公開の一覧から重複が消える
    const rt = await createLocalRuntime({ LOCAL_DATA_DIR: dir });
    const session = await rt.auth.issueGuest();
    const listed = await handle({ method: 'GET', path: '/events', query: { limit: '50' }, headers: {}, userId: session.userId }, rt.deps);
    const listedBody = (typeof listed.body === 'string' ? JSON.parse(listed.body) : listed.body) as { data: { eventId: string }[] };
    const ids = listedBody.data.map((e) => e.eventId);
    assert.ok(ids.includes('evt_b') && !ids.includes('evt_a'), `重複が一覧に出ている: ${ids.join()}`);

    // 14日以内は詳細ページを取り直さず、前回の番号を使う
    fetched.length = 0;
    await tables.sourceSites.put({ ...(await tables.sourceSites.get('sd'))!, lastContentHash: null, lastCollectedAt: null });
    await runCollection(tables, services);
    assert.deepEqual(fetched, ['https://example.jp/cal']);
    assert.equal((await tables.events.get('evt_b'))?.contactPhone, '050-1793-6363');

    // 一覧が前回と同じ(AI を呼ばない)でも、14日を過ぎたイベントは詳細ページで電話を確かめ直す
    fetched.length = 0;
    let extractCalls = 0;
    const evtB = (await tables.events.get('evt_b'))!;
    const { contactPhone: _drop, ...noPhone } = evtB;
    await tables.events.put({ ...noPhone, detailCheckedAt: '2026-10-01T00:00:00Z' });
    await tables.sourceSites.put({ ...(await tables.sourceSites.get('sd'))!, lastCollectedAt: null });
    const run3 = await runCollection(tables, { ...services, extract: async () => { extractCalls++; return []; } });
    assert.equal(extractCalls, 0);
    assert.equal((await tables.sourceSites.get('sd'))?.lastResult?.status, 'skipped_unchanged');
    assert.deepEqual(fetched, ['https://example.jp/cal', 'https://example.jp/circus.html']);
    assert.equal((await tables.events.get('evt_b'))?.contactPhone, '050-1793-6363');
    assert.equal(run3.eventsUpdated, 0);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

await check('中止・延期の判定: 告知は中止、「雨天中止」「中止の場合は」のような条件つきは中止にしない', () => {
  assert.ok(saysCancelled('【中止】第50回宇和島市吉田町マラソン大会'));
  assert.ok(saysCancelled('喜光地未来づくり土曜夜市の開催を延期します'));
  assert.ok(saysCancelled('おはなし会(中止)'));
  assert.ok(!saysCancelled('せとうちみなとマルシェ(雨天中止)'));
  assert.ok(!saysCancelled('荒天の場合は延期します'));
  assert.ok(!saysCancelled('中止の場合はホームページでお知らせします'));
  assert.ok(!saysCancelled('林野火災アラート時は中止'));
  assert.ok(!saysCancelled('【締切を12月17日まで延長!】ちびっこ駅伝大会'));
  assert.equal(withoutCancelWords('【中止】第50回宇和島市吉田町マラソン大会'), '第50回宇和島市吉田町マラソン大会');
  assert.equal(titleCore(withoutCancelWords('西条市うちぬきマラソン大会の開催中止について')), titleCore('西条市うちぬきマラソン大会'));
  assert.equal(validateExtracted({ ...base, title: '【中止】秋まつり' }, TODAY).ok && (validateExtracted({ ...base, title: '【中止】秋まつり' }, TODAY) as { event: { cancelled: boolean } }).event.cancelled, true);
  assert.equal((validateExtracted({ ...base, cancelled: true }, TODAY) as { event: { cancelled: boolean } }).event.cancelled, true);
  assert.equal((validateExtracted(base, TODAY) as { event: { cancelled: boolean } }).event.cancelled, false);
});

await check('一覧のページでの様子: 名前がある / 同じ行に中止 / 名前が無い(丸括弧の「(中止)」は残し、「(雨天中止)」は無視)', () => {
  const lines = listLines('本文\n2026年12月1日更新第71回大洲市寒中水泳大会」の開催について [https://x.jp/1.html]\n【中止】ピップスおはなし会\nマルシェ(雨天中止)\n大会(中止) 12月20日');
  assert.equal(listStatus(lines, '第71回大洲市寒中水泳大会'), 'present');
  assert.equal(listStatus(lines, '【図書館】ピップスおはなし会'), 'cancelled');
  assert.equal(listStatus(lines, 'マルシェ'), 'present', '4文字未満は照合しない(残す)');
  assert.equal(listStatus(lines, 'せとうちみなとマルシェ'), 'absent');
  assert.equal(listStatus(listLines('みなとマルシェ交流会(雨天中止)'), 'みなとマルシェ交流会'), 'present');
  assert.equal(listStatus(listLines('第3回 子ども大会(中止)'), '第3回子ども大会'), 'cancelled');
});

await check('runCollection: 中止の告知・出典から消えた・詳細ページが404のイベントは隠す。お知らせから押し出されただけのものは残す', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-collect-cancel-'));
  try {
    const tables = createLocalTables(dir);
    const site: SourceSite = {
      siteId: 'sc', name: '西条市 イベント一覧', url: 'https://example.jp/list', fetchType: 'html', permissionType: 'public', permissionNote: '',
      enabled: true, lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: '2026-11-01T00:00:00Z',
    };
    await tables.sourceSites.put(site);
    const mk = (eventId: string, title: string, startDate: string, sourceUrl: string): EventRecord => ({
      eventId, title, description: null, locationName: null, latitude: null, longitude: null, startDate, endDate: startDate, category: 'other',
      imageKey: null, imageUrl: null, source: 'ai_collected', sourceSiteId: 'sc', sourceUrl, displayDeadline: startDate,
      completeness: 'partial', missingFields: [], createdAt: '2026-11-10T00:00:00Z', updatedAt: '2026-11-10T00:00:00Z',
      detailCheckedAt: '2026-11-19T00:00:00Z',
    });
    const D = 'https://example.jp/';
    await tables.events.put(mk('e_cancel_ai', '冬のあそび広場', '2026-12-05', `${D}play.html`)); // AI が中止と返す
    await tables.events.put(mk('e_cancel_list', 'クリスマスおはなし会', '2026-12-20', `${D}story.html`)); // 一覧に「【中止】」
    await tables.events.put(mk('e_gone_list', '親子たこあげ大会', '2026-12-10', 'https://example.jp/list')); // 一覧から消え、詳細ページも無い
    await tables.events.put(mk('e_gone_404', '親子クッキング教室', '2026-12-12', `${D}cook.html`)); // 一覧から消え、詳細ページが404
    await tables.events.put(mk('e_cancel_detail', '冬の星空観察会', '2026-12-14', `${D}star.html`)); // 一覧から消え、詳細の見出しに中止
    await tables.events.put(mk('e_pushed', 'うちぬきマラソン大会', '2026-12-20', `${D}marathon.html`)); // 一覧から押し出されただけ
    await tables.events.put(mk('e_kept', '子ども将棋大会', '2026-12-21', `${D}shogi.html`)); // 一覧にある(AI は返さなかった)
    const list = '本文\n冬のあそび広場は中止します [https://example.jp/play.html]\n【中止】クリスマスおはなし会 [https://example.jp/story.html]\n子ども将棋大会 [https://example.jp/shogi.html]\n雪あそびフェスタ [https://example.jp/snow.html]';
    const pages: Record<string, string> = {
      'https://example.jp/list': `<p>${list.replace(/\n/g, '</p><p>')}</p>`,
      'https://example.jp/star.html': '<title>【中止】冬の星空観察会 - 西条市</title><p>本文</p><p>冬の星空観察会は、中止します。</p>',
      'https://example.jp/marathon.html': '<title>うちぬきマラソン大会 - 西条市</title><p>本文</p><p>雨天の場合は中止します</p>',
      'https://example.jp/snow.html': '<p>問合先</p><p>観光振興係 0897-52-1690</p>',
    };
    const fetchPage: CollectServices['fetchPage'] = async (url) => {
      if (!(url in pages)) throw new CollectError('fetch', 'HTTP 404 が返りました', 404);
      return { url, contentType: 'text/html', body: pages[url]! };
    };
    const ev = (title: string, startDate: string, url: string, cancelled = false) =>
      ({ isEvent: true, eventType: 'other', title, startDate, endDate: startDate, locationName: '', description: '', confidence: 0.9, sourceDetailUrl: url, contactPhone: '', cancelled });
    const services: CollectServices = {
      fetchPage,
      extract: async () => [
        ev('冬のあそび広場', '2026-12-05', `${D}play.html`, true),
        ev('【中止】新春こま回し大会', '2027-01-05', ''), // 既存に無い中止の告知は載せない
        ev('雪あそびフェスタ', '2026-12-27', `${D}snow.html`),
      ],
      geocode: async () => null,
      geminiCalls: () => 1,
      now: () => new Date('2026-11-20T03:00:00Z'),
      dailyBudget: 1000,
      setCallLimit: () => undefined,
      maxRunMs: 60 * 60 * 1000,
    };
    await runCollection(tables, services);
    const byId = new Map((await tables.events.scan()).map((e) => [e.eventId, e]));
    const reason = (id: string) => byId.get(id)?.sourceHidden?.reason ?? null;
    assert.deepEqual(
      ['e_cancel_ai', 'e_cancel_list', 'e_gone_list', 'e_gone_404', 'e_cancel_detail', 'e_pushed', 'e_kept'].map(reason),
      ['cancelled', 'cancelled', 'removed', 'removed', 'cancelled', null, null],
    );
    assert.ok(![...byId.values()].some((e) => e.title.includes('こま回し')), '中止の告知を新しいイベントとして載せてしまった');
    const snow = [...byId.values()].find((e) => e.title === '雪あそびフェスタ');
    assert.equal(snow?.contactPhone, '0897-52-1690');
    assert.deepEqual((await tables.sourceSites.get('sc'))?.lastResult?.hiddenBySource, { cancelled: 3, removed: 2, excluded: 0 });

    // 一般の画面からは消え、予定に入れていた人には「中止」と出る
    const rt = await createLocalRuntime({ LOCAL_DATA_DIR: dir });
    const session = await rt.auth.issueGuest();
    await tables.reservations.put({ userId: session.userId, reservationId: 'r1', eventId: 'e_cancel_ai', eventTitle: '冬のあそび広場', reservedDate: '2026-12-05', status: 'active', createdAt: '2026-11-15T00:00:00Z' });
    await tables.reservations.put({ userId: session.userId, reservationId: 'r2', eventId: 'e_gone_404', eventTitle: '親子クッキング教室', reservedDate: '2026-12-12', status: 'active', createdAt: '2026-11-15T00:00:00Z' });
    await tables.reservations.put({ userId: session.userId, reservationId: 'r3', eventId: 'e_kept', eventTitle: '子ども将棋大会', reservedDate: '2026-12-21', status: 'active', createdAt: '2026-11-15T00:00:00Z' });
    const body = (r: { body?: unknown }) => (typeof r.body === 'string' ? JSON.parse(r.body) : r.body) as { data: Record<string, unknown>[] | Record<string, unknown> };
    const req = (path: string, query: Record<string, string> = {}) => handle({ method: 'GET', path, query, headers: {}, userId: session.userId }, rt.deps);
    const listed = (body(await req('/events', { limit: '50' })).data as { eventId: string }[]).map((e) => e.eventId);
    assert.ok(listed.includes('e_kept') && !listed.includes('e_cancel_ai') && !listed.includes('e_gone_404'), listed.join());
    assert.equal((await req('/events/e_cancel_list')).status, 404);
    const rsv = body(await req('/reservations')).data as { reservationId: string; eventNotice: string | null; dayClosed: boolean }[];
    assert.deepEqual(rsv.map((r) => [r.reservationId, r.eventNotice, r.dayClosed]), [['r1', 'cancelled', true], ['r2', 'ended', true], ['r3', null, false]]);

    // 中止は、一覧に中止の印が無くなって AI がまた返しても戻さない。一覧から消えて隠したものは、また載れば戻す
    const back = list.replace('冬のあそび広場は中止します', '冬のあそび広場').replace('子ども将棋大会', '親子たこあげ大会');
    pages['https://example.jp/list'] = `<p>${back.replace(/\n/g, '</p><p>')}</p>`;
    await tables.sourceSites.put({ ...(await tables.sourceSites.get('sc'))!, lastCollectedAt: null });
    await runCollection(tables, { ...services, extract: async () => [ev('冬のあそび広場', '2026-12-05', `${D}play.html`), ev('親子たこあげ大会', '2026-12-10', '')] });
    assert.equal((await tables.events.get('e_cancel_ai'))?.sourceHidden?.reason, 'cancelled');
    assert.equal((await tables.events.get('e_gone_list'))?.sourceHidden, undefined);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

await check('出典から消えたものが半分を超えるときは、ページの作りが変わったとみなして隠さない', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-collect-guard-'));
  try {
    const tables = createLocalTables(dir);
    await tables.sourceSites.put({
      siteId: 'sg', name: 'g', url: 'https://example.jp/g', fetchType: 'html', permissionType: 'public', permissionNote: '',
      enabled: true, lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: '2026-11-01T00:00:00Z',
    });
    for (const [i, t] of ['あおぞらマルシェ', 'こども音楽会', '親子工作教室', 'ふれあい動物園'].entries()) {
      await tables.events.put({
        eventId: `g${i}`, title: t, description: null, locationName: null, latitude: null, longitude: null, startDate: '2026-12-10', endDate: '2026-12-10',
        category: 'other', imageKey: null, imageUrl: null, source: 'ai_collected', sourceSiteId: 'sg', sourceUrl: 'https://example.jp/g',
        displayDeadline: '2026-12-10', completeness: 'partial', missingFields: [], createdAt: '2026-11-10T00:00:00Z',
      });
    }
    await runCollection(tables, {
      fetchPage: async (url) => ({ url, contentType: 'text/html', body: '<p>本文</p><p>ただいまメンテナンス中です</p>' }),
      extract: async () => [], geocode: async () => null, geminiCalls: () => 1, now: () => new Date('2026-11-20T03:00:00Z'),
      dailyBudget: 1000, setCallLimit: () => undefined, maxRunMs: 60 * 60 * 1000,
    });
    assert.ok((await tables.events.scan()).every((e) => !e.sourceHidden));
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

await check('外国籍の方向けの催し(日本語教室など)は除外し、載っているものも次の収集で隠す。多文化交流のお祭りは残す', async () => {
  assert.equal(reasonOf({ ...base, title: '日本語教室ことばクラス' }), 'not_for_locals');
  assert.equal(reasonOf({ ...base, title: '在住外国人のための防災講座' }), 'not_for_locals');
  assert.equal(reasonOf({ ...base, title: 'Japanese Class for Beginners' }), 'not_for_locals');
  assert.equal(validateExtracted({ ...base, title: '多文化共生フェスタ2026' }, TODAY).ok, true);
  assert.equal(reasonOf({ ...base, title: 'マイナビ インターンシップ＆キャリア発見フェア 松山会場' }), 'admin_service');
  assert.equal(reasonOf({ ...base, title: '令和8年度 四国中央市・ハローワーク合同就職面接会の開催について' }), 'admin_service');
  assert.equal(validateExtracted({ ...base, title: 'トミカ博 in EHIME' }, TODAY).ok, true);
  assert.equal(validateExtracted({ ...base, title: '親子で英語あそび' }, TODAY).ok, true);

  const dir = await mkdtemp(join(tmpdir(), 'ehime-collect-excl-'));
  try {
    const tables = createLocalTables(dir);
    await tables.sourceSites.put({
      siteId: 'sx', name: '西予市 イベントカレンダー', url: 'https://example.jp/cal', fetchType: 'html', permissionType: 'public', permissionNote: '',
      enabled: true, lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: '2026-11-01T00:00:00Z',
    });
    const mk = (eventId: string, title: string): EventRecord => ({
      eventId, title, description: null, locationName: null, latitude: null, longitude: null, startDate: '2026-12-19', endDate: '2026-12-19',
      category: 'other', imageKey: null, imageUrl: null, source: 'ai_collected', sourceSiteId: 'sx', sourceUrl: 'https://example.jp/cal',
      displayDeadline: '2026-12-19', completeness: 'partial', missingFields: [], createdAt: '2026-11-10T00:00:00Z',
    });
    await tables.events.put(mk('x_jp', '日本語教室ことばクラス'));
    await tables.events.put(mk('x_ok', '図書交流館 工作のおしらせ'));
    const page = '<p>本文</p><p>19日 日本語教室(にほんごきょうしつ)ことばクラス</p><p>19日 図書交流館 工作のおしらせ</p>';
    // 一覧は前回と同じ(AI を呼ばない)でも隠す
    const services: CollectServices = {
      fetchPage: async (url) => ({ url, contentType: 'text/html', body: page }),
      extract: async () => [], geocode: async () => null, geminiCalls: () => 0, now: () => new Date('2026-11-20T03:00:00Z'),
      dailyBudget: 1000, setCallLimit: () => undefined, maxRunMs: 60 * 60 * 1000, sleep: async () => undefined,
    };
    await runCollection(tables, services);
    await tables.sourceSites.put({ ...(await tables.sourceSites.get('sx'))!, lastCollectedAt: null });
    await runCollection(tables, services);
    assert.equal((await tables.events.get('x_jp'))?.sourceHidden?.reason, 'excluded');
    assert.equal((await tables.events.get('x_ok'))?.sourceHidden, undefined);
    assert.equal((await tables.sourceSites.get('sx'))?.lastResult?.status, 'skipped_unchanged');
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

await check('ページ送り: 後ろのページほど間隔を空け、間隔の短い順に読む。2ページ目からの状態は pageState に残る', async () => {
  const kira: SourceSite = {
    siteId: 'sk', name: 'きらきらナビ', url: 'https://example.jp/event/', fetchType: 'html', permissionType: 'public', permissionNote: '',
    enabled: true, priority: 'top', lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: '2026-11-01T00:00:00Z',
    pagination: { pattern: 'https://example.jp/event/page/{n}/', maxPages: 4 },
  };
  const town: SourceSite = { ...kira, siteId: 'st', name: '町', url: 'https://example.jp/town/', priority: 'high', pagination: undefined, createdAt: '2026-10-01T00:00:00Z' };
  assert.deepEqual([1, 2, 3, 4, 20].map((n) => pageIntervalDays(kira, n)), [1, 2, 3, 4, 14]);
  assert.equal(pageIntervalDays(town, 3), 12);
  const order = selectDue(expandPages([kira, town]), '2026-11-20').due.map((u) => `${u.siteId}:${u.page}`);
  assert.deepEqual(order, ['sk:1', 'sk:2', 'sk:3', 'sk:4', 'st:1'], '間隔の短い順(top の4ページ目(4日)と high の1ページ目(4日)は優先度の順)');

  const dir = await mkdtemp(join(tmpdir(), 'ehime-collect-page-'));
  try {
    const tables = createLocalTables(dir);
    await tables.sourceSites.put(kira);
    const fetched: string[] = [];
    const services: CollectServices = {
      fetchPage: async (url) => {
        fetched.push(url);
        const n = url.match(/page\/(\d)\//)?.[1] ?? '1';
        return { url, contentType: 'text/html', body: `<p>本文</p><p>${n}ページ目の催し 子ども${n}号まつり</p>` };
      },
      extract: async (text) => {
        const n = text.match(/(\d)ページ目/)?.[1] ?? '1';
        return [{ isEvent: true, eventType: 'festival', title: `子ども${n}号まつり`, startDate: '2026-12-1' + n, endDate: '2026-12-1' + n, locationName: '', description: '', confidence: 0.9 }];
      },
      geocode: async () => null, geminiCalls: () => fetched.length, now: () => new Date('2026-11-20T03:00:00Z'),
      dailyBudget: 1000, setCallLimit: () => undefined, maxRunMs: 60 * 60 * 1000, sleep: async () => undefined,
    };
    const run = await runCollection(tables, services);
    assert.equal(run.eventsAdded, 4);
    const saved = (await tables.sourceSites.get('sk'))!;
    assert.deepEqual(Object.keys(saved.pageState ?? {}).sort(), ['2', '3', '4']);
    assert.ok(saved.pageState?.['3']?.lastContentHash && saved.lastContentHash && saved.page === undefined);
    // 翌日は1ページ目だけ(2ページ目は2日ごと)。ページの中身が同じなら AI を呼ばない
    fetched.length = 0;
    await runCollection(tables, { ...services, now: () => new Date('2026-11-21T03:00:00Z') });
    assert.deepEqual(fetched, ['https://example.jp/event/']);
    // 2ページ目に無いだけでは隠さない(催しはページの間を移るため)
    assert.ok((await tables.events.scan()).every((e) => !e.sourceHidden));
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

await check('サイトをまたぐ重複: 同じ市町・同じ日程で名前が同じか含むなら、後から来た収集元は載せない。別の町の同じ名前はまとめない。中止は別の収集元にも効く', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-collect-cross-'));
  try {
    const tables = createLocalTables(dir);
    const mkSite = (siteId: string, name: string): SourceSite => ({
      siteId, name, url: `https://example.jp/${siteId}`, fetchType: 'html', permissionType: 'public', permissionNote: '',
      enabled: true, lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: '2026-11-01T00:00:00Z',
    });
    await tables.sourceSites.put(mkSite('kira', 'きらきらナビ'));
    const ev = (eventId: string, siteId: string, title: string, municipality: string | undefined, start: string): EventRecord => ({
      eventId, title, description: null, locationName: null, latitude: null, longitude: null, startDate: start, endDate: start, category: 'other',
      imageKey: null, imageUrl: null, source: 'ai_collected', sourceSiteId: siteId, sourceUrl: `https://example.jp/${siteId}`, displayDeadline: start,
      completeness: 'partial', missingFields: [], createdAt: '2026-11-10T00:00:00Z', ...(municipality ? { municipality } : {}),
    });
    await tables.events.put(ev('n1', 'niihama', '喜光地未来づくり土曜夜市', 'niihama', '2026-12-19'));
    await tables.events.put(ev('m1', 'matsuyama', 'クリスマス会', 'matsuyama', '2026-12-20'));
    await tables.events.put(ev('u1', 'uwajima', 'キャンディサーカス愛媛公演', 'uwajima', '2026-12-26'));
    await tables.events.put({ ...ev('biz', 'x', 'あおぞらマルシェ', 'iyo', '2026-12-27'), source: 'user_submitted', sourceSiteId: null });
    const c = (title: string, start: string, locationName: string, cancelled = false) =>
      ({ isEvent: true, eventType: 'other', title, startDate: start, endDate: start, locationName, description: '', confidence: 0.9, cancelled });
    const services: CollectServices = {
      fetchPage: async (url) => ({ url, contentType: 'text/html', body: '<p>本文</p><p>一覧</p>' }),
      extract: async () => [
        c('【新居浜市】喜光地未来づくり土曜夜市', '2026-12-19', '新居浜市：喜光地商店街'), // 同じ催し → 載せない
        c('クリスマス会', '2026-12-20', '今治市：児童館'), // 別の町 → 載せる
        c('キャンディサーカス愛媛公演', '2026-12-26', '宇和島市', true), // 中止の告知 → 宇和島市の方を隠す
        c('あおぞらマルシェ', '2026-12-27', ''), // 利用者の掲載と同じ → 載せない
      ],
      geocode: async () => null, geminiCalls: () => 1, now: () => new Date('2026-11-20T03:00:00Z'),
      dailyBudget: 1000, setCallLimit: () => undefined, maxRunMs: 60 * 60 * 1000, sleep: async () => undefined,
    };
    const run = await runCollection(tables, services);
    const all = await tables.events.scan();
    assert.equal(run.eventsAdded, 1);
    assert.deepEqual(all.filter((e) => e.sourceSiteId === 'kira').map((e) => e.title), ['クリスマス会']);
    assert.equal((await tables.events.get('u1'))?.sourceHidden?.reason, 'cancelled');
    assert.equal((await tables.events.get('n1'))?.sourceSiteId, 'niihama', '先に載せた収集元を上書きしてしまった');
    assert.equal((await tables.sourceSites.get('kira'))?.lastResult?.crossSiteSkipped, 2);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

await check('収集元の API: ページ送りは {n} を1つ含む同じホストの URL・2〜20ページだけ。null で外す', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-site-api-'));
  try {
    const rt = await createLocalRuntime({ LOCAL_DATA_DIR: dir, ADMIN_API_KEY: 'k' });
    const call = (method: string, path: string, body: unknown) =>
      handle({ method, path, query: {}, headers: { 'x-admin-key': 'k' }, body: JSON.stringify(body) }, rt.deps);
    const base = { name: 'n', url: 'https://example.jp/event/', fetchType: 'html', permissionType: 'public' };
    assert.equal((await call('POST', '/admin/source-sites', { ...base, pagination: { pattern: 'https://example.jp/event/page/2/', maxPages: 3 } })).status, 400);
    assert.equal((await call('POST', '/admin/source-sites', { ...base, pagination: { pattern: 'https://other.jp/event/page/{n}/', maxPages: 3 } })).status, 400);
    assert.equal((await call('POST', '/admin/source-sites', { ...base, pagination: { pattern: 'https://example.jp/event/page/{n}/', maxPages: 21 } })).status, 400);
    const ok = await call('POST', '/admin/source-sites', { ...base, pagination: { pattern: 'https://example.jp/event/page/{n}/', maxPages: 9 } });
    assert.equal(ok.status, 201);
    const id = (typeof ok.body === 'string' ? JSON.parse(ok.body) : ok.body).data.siteId as string;
    await rt.deps.tables.sourceSites.put({ ...(await rt.deps.tables.sourceSites.get(id))!, pageState: { '2': { lastCollectedAt: null, lastContentHash: 'h', lastResult: null } } });
    assert.equal((await call('PUT', `/admin/source-sites/${id}`, { pagination: null })).status, 200);
    const after = await rt.deps.tables.sourceSites.get(id);
    assert.ok(after && !after.pagination && !after.pageState);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

await check('runCollection: Gemini の混雑(503)などの一時的な失敗は、その回の最後に1回だけ試し直す / 一時的でない失敗は試し直さない', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-collect-retry-'));
  try {
    const tables = createLocalTables(dir);
    const mkSite = (siteId: string): SourceSite => ({
      siteId, name: siteId, url: `https://example.jp/${siteId}`, fetchType: 'html', permissionType: 'public', permissionNote: '',
      enabled: true, lastCollectedAt: null, lastResult: null, lastContentHash: null, createdAt: `2026-11-0${siteId.length}T00:00:00Z`,
    });
    for (const id of ['ok', 'busy', 'down', 'badjs']) await tables.sourceSites.put(mkSite(id));
    const tries = new Map<string, number>();
    const slept: number[] = [];
    let siteNow = '';
    const services: CollectServices = {
      fetchPage: async (url) => {
        siteNow = url.split('/').pop()!;
        return { url, contentType: 'text/html', body: `<p>本文 ${siteNow}</p>` };
      },
      extract: async () => {
        const n = (tries.get(siteNow) ?? 0) + 1;
        tries.set(siteNow, n);
        if (siteNow === 'busy' && n === 1) throw new CollectError('extract', 'Gemini が HTTP 503 を返しました', 503, true);
        if (siteNow === 'down') throw new CollectError('extract', 'Gemini が HTTP 503 を返しました', 503, true);
        if (siteNow === 'badjs') throw new CollectError('extract', 'Gemini応答のJSON解析に失敗');
        return [];
      },
      geocode: async () => null,
      geminiCalls: () => [...tries.values()].reduce((a, b) => a + b, 0),
      now: () => new Date('2026-11-20T03:00:00Z'),
      dailyBudget: 1000,
      setCallLimit: () => undefined,
      maxRunMs: 60 * 60 * 1000,
      sleep: async (ms) => { slept.push(ms); },
    };
    const run = await runCollection(tables, services);
    assert.deepEqual(Object.fromEntries(tries), { ok: 1, busy: 2, down: 2, badjs: 1 });
    assert.equal(slept.length, 1, '試し直しの前の待ちは1回だけ');
    assert.deepEqual(run.retried?.map((r) => [r.siteId, r.ok]).sort(), [['busy', true], ['down', false]]);
    assert.deepEqual([run.sitesSucceeded, run.sitesFailed, run.sitesProcessed], [2, 2, 4]);
    assert.deepEqual(run.failures.map((f) => f.siteId).sort(), ['badjs', 'down']);
    assert.equal((await tables.sourceSites.get('busy'))?.lastResult?.status, 'success');
    assert.equal((await tables.sourceSites.get('down'))?.lastResult?.status, 'failed');
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

// ---------- ログのサニタイズ ----------
await check('ログ payload: 禁止キー(phone/tel/contact/email/name/address 等)を再帰的に除去', () => {
  const out = sanitizePayload({
    eventId: 'evt_1', via: 'recommend', phone: '089-000-0000', contactPhone: 'x', applicantContact: 'x', email: 'a@b.c',
    userName: 'x', address: 'x', latitude: 1, nested: { tel: 'x', ok: 1, deep: { mailAddress: 'x', keep: true } }, list: [{ name: 'x', n: 1 }],
  });
  assert.deepEqual(out, { eventId: 'evt_1', via: 'recommend', nested: { ok: 1, deep: { keep: true } }, list: [{ n: 1 }] });
});

// ---------- Lambda アダプタ / メール失敗時の挙動 ----------
await check('Lambda: HTTP API v2 イベント → ApiRequest(ステージ除去・sub・ヘッダ小文字・base64)', () => {
  const req = toApiRequest({
    rawPath: '/prod/events/recommend',
    queryStringParameters: { limit: '3' },
    headers: { 'X-Admin-Key': 'KEY-AAAA' },
    body: Buffer.from('{"a":1}').toString('base64'),
    isBase64Encoded: true,
    requestContext: { requestId: 'r1', stage: 'prod', http: { method: 'get' }, authorizer: { jwt: { claims: { sub: 'sub-123' } } } },
  }, 'prod');
  assert.deepEqual([req.method, req.path, req.userId, req.headers['x-admin-key'], req.body, req.query.limit], ['GET', '/events/recommend', 'sub-123', 'KEY-AAAA', '{"a":1}', '3']);
  assert.equal(stripStage('/events', 'prod', '$default'), '/events');
  assert.equal(stripStage('/stg/events', '', 'stg'), '/events');
  assert.equal(stripStage('/prod', 'prod', undefined), '/');
  const anon = toApiRequest({ rawPath: '/auth/guest', requestContext: { http: { method: 'POST' } } }, '');
  assert.equal(anon.userId, undefined);
});
await check('POST /submissions: メール送信が失敗しても申請は保存され 201', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ehime-mail-'));
  const warn = console.warn;
  const warnings: string[] = [];
  console.warn = (...args: unknown[]) => { warnings.push(args.join(' ')); };
  try {
    const rt = await createLocalRuntime({ LOCAL_DATA_DIR: dir, ADMIN_API_KEY: 'k', OPERATOR_EMAIL: 'ops@example.com', SENDER_EMAIL: 'from@example.com' });
    const deps = { ...rt.deps, mailer: { send: async () => { throw new Error('SES down'); } } };
    const session = await rt.auth.issueGuest();
    const res = await handle({
      method: 'POST', path: '/submissions', query: {}, headers: {}, userId: session.userId,
      body: JSON.stringify({ eventDraft: { title: 't', startDate: '2026-12-01', locationName: 'l', description: 'd', priceBand: 'free', reservationRequired: false }, applicantContact: '090-1111-2222', phonePublishAllowed: false }),
    }, deps);
    assert.equal(res.status, 201);
    assert.equal((await deps.tables.submissions.scan()).length, 1);
    assert.ok(warnings.some((w) => w.includes('SES down')), '警告ログが無い');
    assert.ok(warnings.every((w) => !w.includes('090-1111-2222')), '警告ログに電話番号が出ている');
  } finally {
    console.warn = warn;
    await rm(dir, { recursive: true, force: true });
  }
});

// ---------- 承認時の座標付与(手動指定 / ジオコーダー注入) ----------
await runApproveGeocodeChecks(check);

console.log(failed === 0 ? '\n全ケース PASS' : `\n${failed} 件 FAIL`);
process.exit(failed === 0 ? 0 : 1);
