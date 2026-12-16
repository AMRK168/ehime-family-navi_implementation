// 0. ダッシュボード: 実証実験の数字(GET /admin/dashboard)。事業者のメンバーとその操作は API の側で外してある。
import { barList, dailyBars } from '../charts.js';
import {
  AGE_LABELS, ALT_APP_LABELS, CHILD_AGE_LABELS, CHILDREN_LABELS, INTEREST_LABELS, labelOf, LOCKED_PAGE_LABELS,
  CONTACT_METHOD_LABELS, MUNICIPALITY_NAMES, SEARCH_METHOD_LABELS, SOURCE_LABELS, VIA_LABELS,
} from '../labels.js';
import { api, badge, dateLabel, emptyState, filterTabs, h, jst, pct, SUBMISSION_STATUS } from '../lib.js';
import { getStartDate, setStartDate } from '../settings.js';

const PERIODS = [['7', '7日'], ['14', '14日'], ['30', '30日'], ['90', '90日']];
const DEFAULT_DAYS = '30';
const SERIES = [
  { key: 'newUsers', label: '新規の利用者', tone: 'new', sum: true },
  { key: 'activeUsers', label: '利用した人', tone: 'active', sum: false },
  { key: 'reservations', label: '予定に入れた数', tone: 'rsv', sum: true },
  { key: 'visits', label: '来訪の記録', tone: 'visit', sum: true },
];

export async function render(root, route) {
  const days = PERIODS.some(([v]) => v === route.query.get('days')) ? route.query.get('days') : DEFAULT_DAYS;
  const start = getStartDate();
  const d = await api('GET', `/dashboard?days=${days}${start ? `&start=${start}` : ''}`);
  const csv = h('button', { type: 'button', class: 'btn' }, 'CSV で保存');
  csv.addEventListener('click', () => downloadCsv(d));
  root.replaceChildren(
    h('header', { class: 'page-head' },
      h('h1', {}, 'ダッシュボード'),
      h('p', { class: 'lead' },
        `${dateLabel(d.daily?.[0]?.date)}〜${dateLabel(d.daily?.at(-1)?.date)}(${d.days}日間)の集計です。${jst(d.generatedAt)} 時点。`),
      h('p', { class: 'note' }, `事業者のメンバー(${d.excludedBusinessMembers ?? 0}端末)とその操作は数えていません。` +
        (d.start ? `集計の開始日(${d.start})より前に作られた利用者(${d.excludedBeforeStart ?? 0}件)とその記録も数えていません(記録は残っています)。` : '')),
      h('p', { class: 'note' }, '「利用者」はブラウザの数です。同じ人のスマホとPCは別に数えます。')),
    h('div', { class: 'toolbar' }, filterTabs(PERIODS, days, (v) => `#/dashboard?days=${v}`), startControl(start), csv),
    h('div', { class: 'kpi-grid' }, usersCard(d.users), reservationsCard(d.reservations, d.visits), listingsCard(d.submissions)),
    dailyCard(d.daily ?? []),
    h('div', { class: 'two-col' }, funnelCard(d.funnel ?? []), topEventsCard(d.topEvents ?? [])),
    attributesCard(d.attributes, d.users?.total ?? 0),
    h('div', { class: 'two-col' }, otherCard(d.other ?? {}), collectionCard(d.collection ?? [])));
}

/** 集計の開始日(実証実験の開始日)。このPCのブラウザに保存する。 */
function startControl(start) {
  const input = h('input', { type: 'date', class: 'input input-short', value: start ?? '', 'aria-label': '集計の開始日' });
  const apply = h('button', { type: 'button', class: 'btn btn-small' }, start ? '変更' : '設定');
  const clear = h('button', { type: 'button', class: 'btn btn-small' }, '解除');
  apply.addEventListener('click', () => {
    setStartDate(input.value);
    window.dispatchEvent(new HashChangeEvent('hashchange'));
  });
  clear.addEventListener('click', () => {
    setStartDate(null);
    window.dispatchEvent(new HashChangeEvent('hashchange'));
  });
  return h('div', { class: 'inline-field' }, h('span', { class: 'field-label' }, '集計の開始日'), input, apply, start ? clear : null);
}

// ---------- 数のカード ----------

/** 数1つ。sub は1行の文字か、行の配列。wide なら横いっぱいに使う。 */
function stat(label, value, sub, wide = false) {
  const lines = Array.isArray(sub) ? sub : sub ? [sub] : [];
  return h('div', { class: wide ? 'stat stat-wide' : 'stat' },
    h('div', { class: 'stat-label' }, label),
    h('div', { class: 'stat-value' }, value),
    lines.map((line) => h('div', { class: 'stat-sub' }, line)));
}

function n(v) {
  return v === undefined || v === null ? '—' : Number(v).toLocaleString('ja-JP');
}

function usersCard(u = {}) {
  return h('section', { class: 'card kpi' },
    h('h3', {}, '利用者'),
    h('div', { class: 'stat-grid' },
      stat('総数', `${n(u.total)}人`, `直近7日の新規 ${n(u.new7d)}人`),
      stat('期間内の新規', `${n(u.newInPeriod)}人`),
      stat('DAU / WAU / MAU', `${n(u.dau)} / ${n(u.wau)} / ${n(u.mau)}`, '今日・7日・30日に使った人'),
      stat('再訪率', pct(u.returningRate),
        [`予定に入れた人 ${pct(u.returningRateReservers)}`, `入れていない人 ${pct(u.returningRateOthers)}`])),
    h('p', { class: 'hint' }, '再訪率は、記録のある人のうち2日以上使った人の割合です。'));
}

function reservationsCard(r = {}, v = {}) {
  return h('section', { class: 'card kpi' },
    h('h3', {}, '予定・来訪'),
    h('div', { class: 'stat-grid' },
      stat('予定に入れた数', `${n(r.active)}件`, `外した ${n(r.cancelled)}件`),
      stat('予定に入れた人数', `${n(r.users)}人`),
      stat('来訪記録', `${n(v.total)}件`, `記録した人 ${n(v.users)}人`),
      stat('予定あたりの来訪率', pct(v.perReservation)),
      stat('掲載(事業者)イベントを予定に入れた数', `${n(r.onUserSubmittedEvents)}件`, null, true)));
}

function listingsCard(s = {}) {
  const rate = s.started > 0 ? `${Math.round((s.completed / s.started) * 1000) / 10}%` : '—';
  const byStatus = Object.entries(s.byStatus ?? {});
  return h('section', { class: 'card kpi' },
    h('h3', {}, '掲載'),
    h('div', { class: 'stat-grid' },
      stat('申請フォームを開いた → 送信', `${n(s.started)} → ${n(s.completed)}`, `完了率 ${rate}`, true),
      stat('事業者', `有効 ${n(s.businessesActive)} / 停止 ${n(s.businessesStopped)}`, null, true)),
    h('h4', {}, '申請の状態別'),
    byStatus.length === 0
      ? h('p', { class: 'muted small' }, '申請はまだありません')
      : h('ul', { class: 'chips' }, byStatus.map(([k, c]) => h('li', {}, badge(SUBMISSION_STATUS[k] ?? k, k), ` ${n(c)}件`))));
}

// ---------- 日ごとの推移 ----------

function dailyCard(daily) {
  const charts = SERIES.map((sr) => {
    const values = daily.map((x) => Number(x[sr.key] ?? 0));
    const total = values.reduce((a, b) => a + b, 0);
    const summary = sr.sum
      ? `合計 ${n(total)}`
      : `1日平均 ${daily.length ? Math.round((total / daily.length) * 10) / 10 : 0}・最大 ${Math.max(0, ...values)}`;
    return dailyBars(daily, sr.key, sr.label, sr.tone, summary);
  });
  return h('section', { class: 'card' },
    h('div', { class: 'card-head' }, h('h3', {}, '日ごとの推移'), h('span', { class: 'hint' }, '棒にマウスを載せると日付と数が出ます')),
    daily.length === 0 ? emptyState('この期間の記録はありません') : h('div', { class: 'chart-grid-wrap' }, charts));
}

/** 日ごとの数を CSV(Excel で開けるよう BOM 付きの UTF-8)で保存する。 */
function downloadCsv(d) {
  const header = ['日付', '新規の利用者', '利用した人', '予定に入れた数', '来訪の記録'];
  const lines = [header, ...(d.daily ?? []).map((x) => [x.date, x.newUsers, x.activeUsers, x.reservations, x.visits])]
    .map((row) => row.map((c) => `"${String(c ?? '').replaceAll('"', '""')}"`).join(','));
  const blob = new Blob(['\uFEFF', lines.join('\r\n'), '\r\n'], { type: 'text/csv;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const a = h('a', { href: url, download: `dashboard-daily-${d.daily?.at(-1)?.date ?? 'data'}-${d.days}d.csv`, hidden: true });
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

// ---------- 経路別のファネル・人気のイベント ----------

function funnelCard(funnel) {
  const sum = (k) => funnel.reduce((a, f) => a + Number(f[k] ?? 0), 0);
  const total = { impressions: sum('impressions'), taps: sum('taps'), detailViews: sum('detailViews'), reservations: sum('reservations'), visits: sum('visits') };
  total.impressionToReservation = total.impressions > 0 ? Math.round((total.reservations / total.impressions) * 1000) / 10 : null;
  const row = (label, f, cls) => h('tr', { class: cls },
    h('th', { scope: 'row' }, label),
    h('td', { class: 'num' }, n(f.impressions)),
    h('td', { class: 'num' }, n(f.taps)),
    h('td', { class: 'num' }, n(f.detailViews)),
    h('td', { class: 'num' }, n(f.reservations)),
    h('td', { class: 'num' }, n(f.visits)),
    h('td', { class: 'num' }, pct(f.impressionToReservation)));
  return h('section', { class: 'card col' },
    h('h3', {}, '経路別のファネル'),
    funnel.length === 0 ? h('p', { class: 'muted' }, '表示・タップの記録はまだありません') : h('table', { class: 'table table-compact' },
      h('thead', {}, h('tr', {},
        h('th', {}, '経路'), h('th', { class: 'num' }, '表示'), h('th', { class: 'num' }, 'タップ'), h('th', { class: 'num' }, '詳細'),
        h('th', { class: 'num' }, '予定'), h('th', { class: 'num' }, '来訪'), h('th', { class: 'num' }, '表示→予定'))),
      h('tbody', {}, funnel.map((f) => row(labelOf(VIA_LABELS, f.via), f)), row('合計', total, 'row-total'))),
    h('p', { class: 'hint' }, 'アプリの操作の記録(ログ)の件数です。全期間の合計です。'));
}

function topEventsCard(events) {
  return h('section', { class: 'card col' },
    h('h3', {}, '人気のイベント(上位10件)'),
    events.length === 0 ? h('p', { class: 'muted' }, '予定・来訪・詳細の表示はまだありません') : h('table', { class: 'table table-compact' },
      h('thead', {}, h('tr', {},
        h('th', { class: 'num' }, '#'), h('th', {}, 'イベント'), h('th', { class: 'num' }, '予定'), h('th', { class: 'num' }, '来訪'), h('th', { class: 'num' }, '詳細'))),
      h('tbody', {}, events.map((e, i) => h('tr', {},
        h('td', { class: 'num muted' }, String(i + 1)),
        h('td', {},
          h('div', { class: 'clamp', title: e.title }, e.title ?? '(無題)'),
          h('div', { class: 'hint' }, e.source ? h('span', { class: 'tag tag-plain' }, labelOf(SOURCE_LABELS, e.source)) : null, ' ', h('code', {}, e.eventId))),
        h('td', { class: 'num' }, n(e.reservations)),
        h('td', { class: 'num' }, n(e.visits)),
        h('td', { class: 'num' }, n(e.detailViews)))))),
    h('p', { class: 'hint' }, '予定は外されていないものだけ。全期間の合計です。'));
}

// ---------- 利用者属性 ----------

/** 決まった並びの選択肢を行にする。並びに無い値は後ろに足す。 */
function ordered(counts, labels) {
  const keys = [...Object.keys(labels), ...Object.keys(counts).filter((k) => !(k in labels))];
  return keys.filter((k) => (counts[k] ?? 0) > 0 || k in labels).map((k) => ({ label: labelOf(labels, k), count: counts[k] ?? 0 }));
}

function byCount(counts, labels) {
  return Object.entries(counts).sort((a, b) => b[1] - a[1]).map(([k, c]) => ({ label: labelOf(labels, k), count: c }));
}

function withUnanswered(rows, base) {
  const unanswered = base - rows.reduce((a, r) => a + r.count, 0);
  return unanswered > 0 ? [...rows, { label: '未回答', count: unanswered, muted: true }] : rows;
}

function attributesCard(a = {}, totalUsers) {
  const base = a.usersWithAttributes ?? 0;
  const children = a.children ?? {};
  const block = (title, rows, hint) => h('div', { class: 'attr-block' }, h('h4', {}, title), barList(rows, base), hint ? h('p', { class: 'hint' }, hint) : null);
  return h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h3', {}, '利用者属性'),
      h('span', { class: 'attr-rate' }, '属性の回答率 ', h('strong', {}, pct(a.rate)), ` (${n(base)} / ${n(totalUsers)}人)`)),
    base === 0 ? h('p', { class: 'muted' }, '属性を回答した人はまだいません') : h('div', { class: 'attr-grid' },
      block('年代', withUnanswered(ordered(a.ageBand ?? {}, AGE_LABELS), base)),
      block('市町', withUnanswered(byCount(a.municipality ?? {}, MUNICIPALITY_NAMES), base)),
      block('子ども', ['with', 'without', 'unknown'].map((k) => ({ label: CHILDREN_LABELS[k], count: children[k] ?? 0, muted: k === 'unknown' }))),
      block('子どもの年齢帯', ordered(a.childAgeBands ?? {}, CHILD_AGE_LABELS), '複数回答。割合は回答した人に対して'),
      block('興味カテゴリ', byCount(a.interests ?? {}, INTEREST_LABELS), '複数回答。割合は回答した人に対して')),
    h('p', { class: 'hint' }, '割合は、属性を回答した人(全期間)に対するものです。'));
}

// ---------- その他・収集 ----------

function countList(counts, labels) {
  const rows = byCount(counts ?? {}, labels);
  return rows.length === 0 ? h('span', { class: 'muted' }, 'なし') : h('ul', { class: 'chips' }, rows.map((r) => h('li', {}, `${r.label} ${n(r.count)}`)));
}

function otherCard(o) {
  return h('section', { class: 'card col' },
    h('h3', {}, 'その他'),
    h('dl', { class: 'info info-wide' },
      h('dt', {}, 'スケジュールを開いた回数'), h('dd', {}, `${n(o.scheduleOpened ?? 0)}回`),
      h('dt', {}, '準備中ページの表示'), h('dd', {}, countList(o.lockedPageViews, LOCKED_PAGE_LABELS)),
      h('dt', {}, 'LINE / Instagram 起動'), h('dd', {}, countList(o.altAppLaunch, ALT_APP_LABELS)),
      h('dt', {}, '検索の方法別'), h('dd', {}, countList(o.searches, SEARCH_METHOD_LABELS)),
      h('dt', {}, '主催者への連絡'), h('dd', {}, countList(o.organizerContact, CONTACT_METHOD_LABELS))),
    h('p', { class: 'hint' }, '全期間の回数です。'));
}

function collectionCard(runs) {
  return h('section', { class: 'card col' },
    h('div', { class: 'card-head' }, h('h3', {}, '収集(最近7回)'), h('a', { href: '#/collection', class: 'small-link' }, '収集の画面へ')),
    runs.length === 0 ? h('p', { class: 'muted' }, '実行の記録はまだありません') : h('table', { class: 'table table-compact' },
      h('thead', {}, h('tr', {},
        h('th', {}, '開始(JST)'), h('th', { class: 'num' }, '成功'), h('th', { class: 'num' }, '失敗'), h('th', { class: 'num' }, '延期'),
        h('th', { class: 'num' }, '追加'), h('th', { class: 'num' }, '更新'))),
      h('tbody', {}, runs.map((r) => h('tr', { class: r.failed > 0 ? 'row-warn' : null },
        h('td', { class: 'nowrap' }, jst(r.startedAt)),
        h('td', { class: 'num' }, n(r.succeeded)),
        h('td', { class: r.failed > 0 ? 'num text-danger' : 'num' }, n(r.failed)),
        h('td', { class: 'num' }, n(r.deferred)),
        h('td', { class: 'num' }, n(r.added)),
        h('td', { class: 'num' }, n(r.updated)))))));
}
