// 1. 申請: 状態で絞り込んだ一覧と、内容・スレッド・承認/見送り。
import {
  api, closedLabel, emptyState, enc, filterTabs, h, hoursLabel, infoList, jst, openDatesLabel, periodLabel, priceLabel,
  recurrenceLabel, reservationLabel, submissionBadge,
} from '../lib.js';
import { renderThread } from '../thread-view.js';
import { approvePanel, approveResult, rejectPanel } from './submission-actions.js';

const FILTERS = [['received', '確認中'], ['published', '掲載中'], ['rejected', '見送り'], ['all', 'すべて']];
/** 承認の応答(画面を描き直しても見えるように、申請 ID ごとに残す)。 */
const approveResults = new Map();

export async function render(root, route, ctx) {
  if (route.id) return renderDetail(root, route.id, ctx);
  const status = FILTERS.some(([v]) => v === route.query.get('status')) ? route.query.get('status') : 'received';
  const items = await api('GET', status === 'all' ? '/submissions' : `/submissions?status=${enc(status)}`);
  root.replaceChildren(
    h('header', { class: 'page-head' }, h('h1', {}, '申請'), h('p', { class: 'lead' }, '利用者・事業者からの掲載の申請です。開いて内容を確認し、承認または見送りを決めます。')),
    filterTabs(FILTERS, status, (v) => `#/submissions?status=${v}`),
    items.length === 0 ? emptyState('該当する申請はありません') : listTable(items));
}

function listTable(items) {
  return h('table', { class: 'table' },
    h('thead', {}, h('tr', {}, h('th', {}, 'イベント名'), h('th', {}, '開催期間'), h('th', {}, '受付'), h('th', {}, '状態'))),
    h('tbody', {}, items.map((s) => h('tr', {},
      h('td', {},
        h('a', { href: `#/submissions/${enc(s.submissionId)}` }, s.eventDraft?.title ?? '(無題)'),
        s.previousEventId ? h('span', { class: 'tag' }, '再申請') : null),
      h('td', {}, periodLabel(s.eventDraft?.startDate, s.eventDraft?.endDate)),
      h('td', { class: 'nowrap' }, jst(s.createdAt)),
      h('td', {}, submissionBadge(s.status))))));
}

async function renderDetail(root, id, ctx) {
  const [all, businesses] = await Promise.all([api('GET', '/submissions'), api('GET', '/businesses')]);
  const s = (all ?? []).find((x) => x.submissionId === id);
  const back = h('a', { href: '#/submissions', class: 'back' }, '← 申請の一覧へ');
  if (!s) {
    root.replaceChildren(back, emptyState('申請が見つかりませんでした'));
    return;
  }
  const d = s.eventDraft ?? {};
  const businessName = s.businessId ? (businesses ?? []).find((b) => b.businessId === s.businessId)?.name : null;
  const rerender = () => renderDetail(root, id, ctx).catch((e) => ctx.flash(e.message));

  const content = h('section', { class: 'card' },
    h('h3', {}, '申請の内容'),
    infoList([
      ['日程', periodLabel(d.startDate, d.endDate)],
      ['開催日の決め方', recurrenceLabel(d.recurrence)],
      ['開催日', openDatesLabel(d.openDates)],
      ['時間', d.hoursNote ? `${hoursLabel(d.hours)}(${d.hoursNote})` : hoursLabel(d.hours)],
      ['お休み', closedLabel(d)],
      ['料金', priceLabel(d.priceBand)],
      ['事前の予約', reservationLabel(d.reservationRequired)],
      ['場所', d.locationName ?? '—'],
      ['ホームページ', /^https?:\/\//i.test(d.websiteUrl ?? '') ? h('a', { href: d.websiteUrl, target: '_blank', rel: 'noopener noreferrer' }, d.websiteUrl) : 'なし'],
      ['説明', h('div', { class: 'prewrap' }, d.description ?? '—')],
      ['画像', d.imageKey ? `あり(${d.imageKey})` : 'なし'],
      ['連絡先の電話', s.applicantContact ?? '—'],
      ['電話の掲載', s.phonePublishAllowed ? '掲載してよい' : '掲載しない'],
      s.previousEventId ? ['再申請', `元のイベント ${s.previousEventId}`] : null,
    ]));

  const state = h('section', { class: 'card' },
    h('h3', {}, '状態'),
    infoList([
      ['状態', submissionBadge(s.status)],
      ['申請ID', s.submissionId],
      ['受付', jst(s.createdAt)],
      ['申請したアカウント', s.submittedByUserId ? h('code', { title: s.submittedByUserId }, s.submittedByUserId.slice(0, 8)) : null],
      s.eventId ? ['イベントID', s.eventId] : null,
      s.businessId ? ['事業者', businessName ? `${businessName}(${s.businessId})` : s.businessId] : null,
      s.approvedAt ? ['承認', jst(s.approvedAt)] : null,
      s.rejectedAt ? ['見送り', jst(s.rejectedAt)] : null,
      s.rejectReason ? ['見送りの理由', s.rejectReason] : null,
    ]));

  const left = h('div', { class: 'col' }, content);
  const result = approveResults.get(id);
  if (result) left.append(approveResult(result));
  if (s.status === 'received') {
    left.append(
      approvePanel(s, businesses, async (r) => {
        approveResults.set(id, r);
        ctx.refreshBadges();
        await rerender();
      }),
      rejectPanel(s, async () => {
        ctx.refreshBadges();
        await rerender();
      }));
  }

  const threadBox = h('div', { class: 'thread' }, h('p', { class: 'muted' }, '読み込み中…'));
  const right = h('div', { class: 'col' }, state,
    h('section', { class: 'card' },
      h('div', { class: 'card-head' }, h('h3', {}, 'やりとり'), h('a', { href: `#/threads/${enc(id)}`, class: 'small-link' }, 'やりとりの画面で開く')),
      threadBox));

  root.replaceChildren(
    back,
    h('header', { class: 'page-head' },
      h('h1', {}, d.title ?? '(無題)', ' ', submissionBadge(s.status))),
    h('div', { class: 'two-col' }, left, right));
  await renderThread(threadBox, id, { onChanged: ctx.refreshBadges }).catch((e) => {
    threadBox.replaceChildren(h('p', { class: 'muted' }, 'やりとりを読み込めませんでした'));
    ctx.flash(e.message);
  });
}
