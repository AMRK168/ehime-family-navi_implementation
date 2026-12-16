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
import { dedupeKey, validateAll, validateExtracted } from '../src/collector/validate.js';
import { createPageFetcher } from '../src/collector/fetchPage.js';
import { isOpenDay, nextOpenDay, parseClosedDates, parseHours } from '../src/core/schedule.js';
import { normalizeLegacyDraft } from '../src/core/handlers/admin.js';
import { normalizePhone, phoneAppearsIn } from '../src/core/phone.js';
import { expandOpenDates, parseRecurrence, recurrenceLabel, requireOpenDates } from '../src/core/recurrence.js';
import type { EventDraft } from '../src/core/types.js';
import { runApproveGeocodeChecks } from './approveGeocodeChecks.js';
import { sanitizePayload } from '../src/core/sanitize.js';
import type { SourceSite } from '../src/core/types.js';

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
