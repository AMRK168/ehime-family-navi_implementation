// 利用者: 匿名のゲストの一覧(GET /admin/guests)。新しい順。絞り込みは読み込んだ分の中で行う。
import { AGE_LABELS, CHILDREN_LABELS, labelOf, MUNICIPALITY_NAMES } from '../labels.js';
import { api, emptyState, h, jst, shortId } from '../lib.js';

const LIMITS = ['200', '500', '1000'];
const DEFAULT_LIMIT = '200';
const PAGE_SIZE = 100;
const ATTR_FILTERS = [['all', 'すべて'], ['with', '属性あり'], ['without', '属性なし']];

/** 画面を描き直しても絞り込みを残す。 */
const state = { attr: 'all', excludeBusiness: true, page: 0 };

export async function render(root, route) {
  const limit = LIMITS.includes(route.query.get('limit')) ? route.query.get('limit') : DEFAULT_LIMIT;
  const data = await api('GET', `/guests?limit=${limit}`);
  const items = data?.items ?? [];
  const tableBox = h('div', {});
  const countLine = h('p', { class: 'hint' });

  const limitSelect = h('select', { class: 'input input-short', 'aria-label': '読み込む人数' },
    LIMITS.map((v) => h('option', { value: v, selected: v === limit }, `新しい順に ${v}人`)));
  limitSelect.addEventListener('change', () => {
    state.page = 0;
    location.hash = `#/guests?limit=${limitSelect.value}`;
  });
  const attrSelect = h('select', { class: 'input input-short', 'aria-label': '属性' },
    ATTR_FILTERS.map(([v, label]) => h('option', { value: v, selected: v === state.attr }, label)));
  attrSelect.addEventListener('change', () => {
    state.attr = attrSelect.value;
    state.page = 0;
    draw();
  });
  const bizCheck = h('input', { type: 'checkbox', checked: state.excludeBusiness });
  bizCheck.addEventListener('change', () => {
    state.excludeBusiness = bizCheck.checked;
    state.page = 0;
    draw();
  });

  function draw() {
    const shown = items.filter((g) =>
      (!state.excludeBusiness || !g.businessId) &&
      (state.attr === 'all' || (state.attr === 'with' ? g.attributes !== null : g.attributes === null)));
    const pages = Math.max(1, Math.ceil(shown.length / PAGE_SIZE));
    state.page = Math.min(state.page, pages - 1);
    const from = state.page * PAGE_SIZE;
    const pageItems = shown.slice(from, from + PAGE_SIZE);
    countLine.textContent = `全 ${data?.total ?? 0}人のうち新しい順に ${items.length}人を読み込み、条件に合う ${shown.length}人を表示しています。`;
    // replaceChildren は null を文字の「null」にするので、無いものは渡さない。
    tableBox.replaceChildren(...[
      shown.length === 0 ? emptyState('条件に合う利用者はいません') : guestTable(pageItems),
      pages > 1 ? pager(state.page, pages, shown.length, from, pageItems.length) : null,
    ].filter(Boolean));
  }

  function pager(page, pages, total, from, count) {
    const prev = h('button', { type: 'button', class: 'btn btn-small', disabled: page === 0 }, '← 前へ');
    const next = h('button', { type: 'button', class: 'btn btn-small', disabled: page >= pages - 1 }, '次へ →');
    prev.addEventListener('click', () => { state.page = page - 1; draw(); });
    next.addEventListener('click', () => { state.page = page + 1; draw(); });
    return h('div', { class: 'pager' }, prev, h('span', { class: 'muted' }, `${from + 1}〜${from + count}人目 / ${total}人(${page + 1}/${pages}ページ)`), next);
  }

  root.replaceChildren(
    h('header', { class: 'page-head' },
      h('h1', {}, '利用者'),
      h('p', { class: 'lead' }, `アプリを使っている匿名の利用者(ゲスト)は全 ${data?.total ?? 0}人です。名前・連絡先は持っていません。`)),
    h('div', { class: 'toolbar toolbar-left' },
      h('label', { class: 'inline-field' }, h('span', { class: 'field-label' }, '読み込む人数'), limitSelect),
      h('label', { class: 'inline-field' }, h('span', { class: 'field-label' }, '属性'), attrSelect),
      h('label', { class: 'check' }, bizCheck, '事業者を除く')),
    countLine,
    tableBox);
  draw();
}

function guestTable(items) {
  return h('table', { class: 'table table-compact table-guests' },
    h('thead', {}, h('tr', {},
      h('th', {}, 'ゲストID'),
      h('th', {}, '作成日時'),
      h('th', {}, '最終利用'),
      h('th', {}, '事業者'),
      h('th', {}, '年代'),
      h('th', {}, '市町'),
      h('th', {}, '子ども'),
      h('th', { class: 'num' }, '興味'),
      h('th', { class: 'num', title: '予定に入れている数(外したものは数えない)' }, '予定'),
      h('th', { class: 'num' }, '来訪'))),
    h('tbody', {}, items.map((g) => {
      const a = g.attributes;
      return h('tr', {},
        h('td', {}, h('code', { title: g.userId }, shortId(g.userId))),
        h('td', { class: 'nowrap' }, jst(g.createdAt)),
        h('td', { class: 'nowrap' }, jst(g.lastSeenAt)),
        h('td', {}, g.businessId ? h('span', { class: 'status status-biz-active', title: g.businessId }, '事業者') : null),
        h('td', {}, a?.ageBand ? labelOf(AGE_LABELS, a.ageBand) : dash(a)),
        h('td', {}, a?.municipality ? labelOf(MUNICIPALITY_NAMES, a.municipality) : dash(a)),
        h('td', {}, a ? labelOf(CHILDREN_LABELS, a.children) : dash(a)),
        h('td', { class: 'num' }, a ? String((a.interests ?? []).length) : dash(a)),
        h('td', { class: 'num' }, String(g.reservations ?? 0)),
        h('td', { class: 'num' }, String(g.visits ?? 0)));
    })));
}

/** 属性が無い人は「—」、属性はあるが未回答の項目は「未回答」。 */
function dash(a) {
  return h('span', { class: 'muted' }, a ? '未回答' : '—');
}
