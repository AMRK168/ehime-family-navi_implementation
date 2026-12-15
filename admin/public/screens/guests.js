// 利用者(ブラウザ): 匿名のゲストの一覧(GET /admin/guests)。新しい順。
// 「誰がいたか」だけを出す。個人ごとの属性・予約・来訪・操作は出さない(行動はダッシュボードで全体の数として見る)。
import { getStartDate } from '../settings.js';
import { api, emptyState, h, jst, shortId } from '../lib.js';

const LIMITS = ['200', '500', '1000'];
const DEFAULT_LIMIT = '200';
const PAGE_SIZE = 100;

/** 画面を描き直しても絞り込みを残す。 */
const state = { excludeBusiness: true, excludeBeforeStart: true, page: 0 };

/** JST の YYYY-MM-DD。 */
function jstDay(iso) {
  return new Date(Date.parse(iso) + 9 * 3600e3).toISOString().slice(0, 10);
}

export async function render(root, route) {
  const limit = LIMITS.includes(route.query.get('limit')) ? route.query.get('limit') : DEFAULT_LIMIT;
  const data = await api('GET', `/guests?limit=${limit}`);
  const items = data?.items ?? [];
  const start = getStartDate();
  const tableBox = h('div', {});
  const countLine = h('p', { class: 'hint' });

  const limitSelect = h('select', { class: 'input input-short', 'aria-label': '読み込む数' },
    LIMITS.map((v) => h('option', { value: v, selected: v === limit }, `新しい順に ${v}件`)));
  limitSelect.addEventListener('change', () => {
    state.page = 0;
    location.hash = `#/guests?limit=${limitSelect.value}`;
  });
  const bizCheck = h('input', { type: 'checkbox', checked: state.excludeBusiness });
  bizCheck.addEventListener('change', () => {
    state.excludeBusiness = bizCheck.checked;
    state.page = 0;
    draw();
  });
  const startCheck = h('input', { type: 'checkbox', checked: state.excludeBeforeStart, disabled: !start });
  startCheck.addEventListener('change', () => {
    state.excludeBeforeStart = startCheck.checked;
    state.page = 0;
    draw();
  });

  function draw() {
    const shown = items.filter((g) =>
      (!state.excludeBusiness || !g.businessId) &&
      (!start || !state.excludeBeforeStart || jstDay(g.createdAt) >= start));
    const pages = Math.max(1, Math.ceil(shown.length / PAGE_SIZE));
    state.page = Math.min(state.page, pages - 1);
    const from = state.page * PAGE_SIZE;
    const pageItems = shown.slice(from, from + PAGE_SIZE);
    countLine.textContent = `全 ${data?.total ?? 0}件のうち新しい順に ${items.length}件を読み込み、条件に合う ${shown.length}件を表示しています。`;
    // replaceChildren は null を文字の「null」にするので、無いものは渡さない。
    tableBox.replaceChildren(...[
      shown.length === 0 ? emptyState('条件に合う利用者はいません') : guestTable(pageItems, start),
      pages > 1 ? pager(state.page, pages, shown.length, from, pageItems.length) : null,
    ].filter(Boolean));
  }

  function pager(page, pages, total, from, count) {
    const prev = h('button', { type: 'button', class: 'btn btn-small', disabled: page === 0 }, '← 前へ');
    const next = h('button', { type: 'button', class: 'btn btn-small', disabled: page >= pages - 1 }, '次へ →');
    prev.addEventListener('click', () => { state.page = page - 1; draw(); });
    next.addEventListener('click', () => { state.page = page + 1; draw(); });
    return h('div', { class: 'pager' }, prev, h('span', { class: 'muted' }, `${from + 1}〜${from + count}件目 / ${total}件(${page + 1}/${pages}ページ)`), next);
  }

  root.replaceChildren(
    h('header', { class: 'page-head' },
      h('h1', {}, '利用者(ブラウザ)'),
      h('p', { class: 'lead' }, `アプリが作った匿名の利用者(ゲスト)は全 ${data?.total ?? 0}件です。名前・連絡先は持っていません。`),
      h('p', { class: 'note' }, 'ゲストはブラウザごとにできます。同じ人のスマホとPC、LINE の中のブラウザで開いた場合などは、別々に数えます。' +
        'ここに出すのは「いつからいたか・最後にいつ使ったか」だけで、個人ごとの操作は出しません(行動はダッシュボードで全体の数として見ます)。')),
    h('div', { class: 'toolbar toolbar-left' },
      h('label', { class: 'inline-field' }, h('span', { class: 'field-label' }, '読み込む数'), limitSelect),
      h('label', { class: 'check' }, bizCheck, '事業者を除く'),
      h('label', { class: 'check' }, startCheck, start ? `集計の開始日(${start})より前を除く` : '集計の開始日より前を除く(ダッシュボードで開始日を設定)')),
    countLine,
    tableBox);
  draw();
}

function guestTable(items, start) {
  return h('table', { class: 'table table-compact table-guests' },
    h('thead', {}, h('tr', {},
      h('th', {}, 'ゲストID'),
      h('th', {}, '作成日時'),
      h('th', {}, '最終利用'),
      h('th', {}, ''))),
    h('tbody', {}, items.map((g) => h('tr', {},
      h('td', {}, h('code', { title: g.userId }, shortId(g.userId))),
      h('td', { class: 'nowrap' }, jst(g.createdAt)),
      h('td', { class: 'nowrap' }, jst(g.lastSeenAt)),
      h('td', {},
        g.businessId ? h('span', { class: 'status status-biz-active', title: g.businessId }, '事業者') : null,
        start && jstDay(g.createdAt) < start ? h('span', { class: 'tag tag-plain' }, '開始日より前') : null)))));
}
