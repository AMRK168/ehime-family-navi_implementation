// 3. 変更の申請: 掲載者からの変更の申請。変更前と変更後を並べ、反映・見送り。
// 相談は 2026-12-15 からやりとりのメッセージになった。それより前の相談は「旧い相談」に分けて、閉じられるようにする。
import {
  api, dateLabel, emptyState, enc, filterTabs, h, infoList, jst, priceLabel, requestBadge,
} from '../lib.js';
import { requestActions } from '../thread-view.js';

const FILTERS = [['open', '確認中'], ['applied', '反映済み'], ['rejected', '見送り']];
const FIELDS = [
  ['title', 'イベント名'],
  ['startDate', '開始日'],
  ['endDate', '終了日'],
  ['locationName', '場所'],
  ['priceBand', '料金'],
  ['hoursNote', '時間の補足'],
  ['reservationRequired', '事前の予約'],
  ['websiteUrl', 'ホームページ'],
  ['description', '説明'],
];

/** 「旧い相談」を開いているか(描き直しても残す)。 */
let consultOpen = false;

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
  const [all, submissions, businesses] = await Promise.all([
    api('GET', '/requests'),
    api('GET', '/submissions'),
    api('GET', '/businesses'),
  ]);
  const changes = (all ?? []).filter((r) => r.type === 'change' && r.status === status);
  const consults = (all ?? []).filter((r) => r.type !== 'change');
  // 変更前は、そのイベントを作った申請の内容(承認時点)で代用する。
  const byEvent = new Map((submissions ?? []).filter((s) => s.eventId).map((s) => [s.eventId, s]));
  const bizName = new Map((businesses ?? []).map((b) => [b.businessId, b.name]));
  const rerender = async () => {
    ctx.refreshBadges();
    await render(root, route, ctx);
  };
  // replaceChildren は null を文字の「null」にするので、無いものは渡さない。
  root.replaceChildren(...[
    h('header', { class: 'page-head' },
      h('h1', {}, '変更の申請'),
      h('p', { class: 'lead' }, '掲載中のイベントについて、事業者から届いた変更の申請です。相談は「やりとり」に届きます。')),
    filterTabs(FILTERS, status, (v) => `#/requests?status=${v}`),
    changes.length === 0
      ? emptyState('該当する変更の申請はありません')
      : h('div', { class: 'stack' }, changes.map((r) => requestCard(r, byEvent.get(r.eventId), bizName, rerender))),
    consults.length > 0 ? consultSection(consults, byEvent, bizName, rerender) : null,
  ].filter(Boolean));
}

function requestCard(r, submission, bizName, rerender) {
  const title = submission?.eventDraft?.title ?? r.eventId;
  const head = h('div', { class: 'card-head' },
    h('h3', {}, h('span', { class: 'tag' }, '変更の申請'), ' ', title),
    requestBadge(r.status));
  const message = r.message ? h('div', { class: 'quote prewrap' }, r.message) : null;
  return h('section', { class: 'card' },
    head,
    meta(r, bizName),
    changeTable(r.changes ?? {}, submission?.eventDraft),
    message ? h('div', {}, h('h4', {}, '添えられたメッセージ'), message) : null,
    links(submission),
    r.status === 'open' ? requestActions(r, rerender) : null);
}

function meta(r, bizName) {
  return infoList([
    ['事業者', `${bizName.get(r.businessId) ?? '(不明)'}(${r.businessId})`],
    ['イベントID', r.eventId],
    ['受付', jst(r.createdAt)],
    r.resolvedAt ? ['処理', jst(r.resolvedAt)] : null,
    r.operatorNote ? ['運営のひとこと', r.operatorNote] : null,
  ]);
}

function links(submission) {
  return submission
    ? h('p', { class: 'links' },
      h('a', { href: `#/threads/${enc(submission.submissionId)}` }, 'やりとりを開く'), '  ',
      h('a', { href: `#/submissions/${enc(submission.submissionId)}` }, '元の申請を見る'))
    : null;
}

/** 旧い相談: 開くと一覧。確認中のものだけ「回答済み」「見送り」で閉じられる。 */
function consultSection(consults, byEvent, bizName, rerender) {
  const open = consults.filter((r) => r.status === 'open').length;
  const sorted = [...consults].sort((a, b) =>
    Number(b.status === 'open') - Number(a.status === 'open') || String(b.createdAt).localeCompare(String(a.createdAt)));
  const details = h('details', { class: 'consult-old', open: consultOpen || null },
    h('summary', {}, `旧い相談(${consults.length}件)`, open > 0 ? h('span', { class: 'status status-req-open' }, `確認中 ${open}件`) : null),
    h('p', { class: 'hint' }, '相談は今は「やりとり」のメッセージとして届きます。ここには、それより前に届いた相談が残っています。返事はやりとりで送り、ここでは閉じるだけにしてください。'),
    h('div', { class: 'stack' }, sorted.map((r) => consultCard(r, byEvent.get(r.eventId), bizName, rerender))));
  details.addEventListener('toggle', () => {
    consultOpen = details.open;
  });
  return details;
}

function consultCard(r, submission, bizName, rerender) {
  return h('section', { class: 'card card-compact' },
    h('div', { class: 'card-head' },
      h('h3', {}, h('span', { class: 'tag tag-plain' }, '旧い相談'), ' ', submission?.eventDraft?.title ?? r.eventId),
      requestBadge(r.status)),
    meta(r, bizName),
    r.message ? h('div', { class: 'quote prewrap' }, r.message) : null,
    links(submission),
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
