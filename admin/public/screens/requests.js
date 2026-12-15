// 3. 変更の申請: 掲載者からの変更の申請・相談。変更前と変更後を並べ、反映・見送り。
import {
  api, dateLabel, emptyState, enc, filterTabs, h, infoList, jst, priceLabel, requestBadge,
} from '../lib.js';
import { requestActions } from '../thread-view.js';

const FILTERS = [['open', '確認中'], ['applied', '反映済み'], ['answered', '回答済み'], ['rejected', '見送り']];
const FIELDS = [
  ['title', 'イベント名'],
  ['startDate', '開始日'],
  ['endDate', '終了日'],
  ['locationName', '場所'],
  ['priceBand', '料金'],
  ['hoursNote', '時間の補足'],
  ['reservationRequired', '事前の予約'],
  ['description', '説明'],
];

function show(key, value) {
  if (value === undefined) return '—';
  if (value === null || value === '') return '(空にする)';
  if (key === 'priceBand') return priceLabel(value);
  if (key === 'reservationRequired') return value ? '必要' : '不要';
  if (key === 'startDate' || key === 'endDate') return dateLabel(value);
  return String(value);
}

export async function render(root, route, ctx) {
  const status = FILTERS.some(([v]) => v === route.query.get('status')) ? route.query.get('status') : 'open';
  const [requests, submissions, businesses] = await Promise.all([
    api('GET', `/requests?status=${enc(status)}`),
    api('GET', '/submissions'),
    api('GET', '/businesses'),
  ]);
  // 変更前は、そのイベントを作った申請の内容(承認時点)で代用する。
  const byEvent = new Map((submissions ?? []).filter((s) => s.eventId).map((s) => [s.eventId, s]));
  const bizName = new Map((businesses ?? []).map((b) => [b.businessId, b.name]));
  const rerender = async () => {
    ctx.refreshBadges();
    await render(root, route, ctx);
  };
  root.replaceChildren(
    h('header', { class: 'page-head' },
      h('h1', {}, '変更の申請'),
      h('p', { class: 'lead' }, '掲載中のイベントについて、事業者から届いた変更の申請と相談です。')),
    filterTabs(FILTERS, status, (v) => `#/requests?status=${v}`),
    (requests ?? []).length === 0
      ? emptyState('該当する変更の申請・相談はありません')
      : h('div', { class: 'stack' }, requests.map((r) => requestCard(r, byEvent.get(r.eventId), bizName, rerender))));
}

function requestCard(r, submission, bizName, rerender) {
  const title = submission?.eventDraft?.title ?? r.eventId;
  const head = h('div', { class: 'card-head' },
    h('h3', {}, h('span', { class: 'tag' }, r.type === 'change' ? '変更の申請' : '相談'), ' ', title),
    requestBadge(r.status));
  const meta = infoList([
    ['事業者', `${bizName.get(r.businessId) ?? '(不明)'}(${r.businessId})`],
    ['イベントID', r.eventId],
    ['受付', jst(r.createdAt)],
    r.resolvedAt ? ['処理', jst(r.resolvedAt)] : null,
    r.operatorNote ? ['運営のひとこと', r.operatorNote] : null,
  ]);
  const body = r.type === 'change' ? changeTable(r.changes ?? {}, submission?.eventDraft) : null;
  const message = r.message ? h('div', { class: 'quote prewrap' }, r.message) : null;
  const links = submission
    ? h('p', { class: 'links' },
      h('a', { href: `#/threads/${enc(submission.submissionId)}` }, 'やりとりを開く'), '  ',
      h('a', { href: `#/submissions/${enc(submission.submissionId)}` }, '元の申請を見る'))
    : null;
  return h('section', { class: 'card' },
    head, meta, body,
    message ? h('div', {}, h('h4', {}, r.type === 'change' ? '添えられたメッセージ' : '相談の内容'), message) : null,
    links,
    r.status === 'open' ? requestActions(r, rerender) : null);
}

function changeTable(changes, before) {
  const keys = FIELDS.filter(([k]) => Object.prototype.hasOwnProperty.call(changes, k));
  return h('div', {},
    h('table', { class: 'table compare' },
      h('thead', {}, h('tr', {},
        h('th', {}, '項目'),
        h('th', {}, '変更前(申請時の内容)'),
        h('th', {}, '変更後'))),
      h('tbody', {}, keys.map(([k, label]) => h('tr', {},
        h('th', { scope: 'row' }, label),
        h('td', { class: 'prewrap before' }, before ? show(k, before[k]) : '(不明)'),
        h('td', { class: 'prewrap after' }, show(k, changes[k])))))),
    h('p', { class: 'hint' }, '変更前は、このイベントを作った申請の内容です。承認後に掲載者が直した日程や、反映済みの変更は含みません。'));
}
