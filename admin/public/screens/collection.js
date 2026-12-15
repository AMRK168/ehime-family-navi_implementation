// 5. 収集: 収集の実行の記録と、収集元サイトの管理(一覧・追加・有効/無効・優先度・編集・削除)。
import { api, emptyState, flash, h, jst } from '../lib.js';
import { addSiteCard, sitesCard } from './source-sites.js';

const RUN_LIMIT = 20;
const STAGE_LABELS = { permission: '許諾', robots: 'robots.txt', fetch: '取得', parse: '解析', extract: '抽出', save: '保存' };

export async function render(root, route) {
  const [runs, sites] = await Promise.all([api('GET', `/collection-runs?limit=${RUN_LIMIT}`), api('GET', '/source-sites')]);
  // 操作のあとは取り直して描き直す(追加のフォームは閉じる)。取り直しの失敗はお知らせ欄に出す。
  const rerender = () => render(root, { ...route, query: new URLSearchParams() })
    .catch((err) => flash(err instanceof Error ? err.message : String(err), 'error'));
  root.replaceChildren(
    h('header', { class: 'page-head' },
      h('h1', {}, '収集'),
      h('p', { class: 'lead' }, `AI によるイベント収集の実行の記録(新しい順に${RUN_LIMIT}件)と、収集元サイトの管理です。`)),
    h('section', { class: 'card' },
      h('h3', {}, '実行の記録'),
      (runs ?? []).length === 0 ? emptyState('実行の記録はまだありません') : runsTable(runs)),
    sitesCard(sites ?? [], rerender),
    addSiteCard(rerender, route.query.get('add') === '1'));
}

function num(v) {
  return v === undefined || v === null ? '—' : String(v);
}

function runsTable(runs) {
  return h('table', { class: 'table table-compact' },
    h('thead', {}, h('tr', {},
      h('th', {}, '開始(JST)'),
      h('th', { class: 'num' }, '成功'),
      h('th', { class: 'num' }, '失敗'),
      h('th', { class: 'num' }, '延期'),
      h('th', { class: 'num' }, '対象外'),
      h('th', { class: 'num' }, '追加'),
      h('th', { class: 'num' }, '更新'),
      h('th', { class: 'num' }, 'Gemini回数'),
      h('th', {}, '停止理由'),
      h('th', {}, '失敗・延期の内容'))),
    h('tbody', {}, runs.map((r) => h('tr', { class: r.sitesFailed > 0 ? 'row-warn' : null },
      h('td', { class: 'nowrap' }, jst(r.startedAt)),
      h('td', { class: 'num' }, num(r.sitesSucceeded)),
      h('td', { class: r.sitesFailed > 0 ? 'num text-danger' : 'num' }, num(r.sitesFailed)),
      h('td', { class: 'num' }, num(r.sitesDeferred ?? 0)),
      h('td', { class: 'num' }, num(r.sitesNotDue ?? 0)),
      h('td', { class: 'num' }, num(r.eventsAdded)),
      h('td', { class: 'num' }, num(r.eventsUpdated)),
      h('td', { class: 'num nowrap' }, r.callBudget ? `${num(r.geminiCalls)}(上限 ${r.callBudget.limit})` : num(r.geminiCalls)),
      h('td', {}, r.stoppedReason ?? '—'),
      h('td', {}, problems(r))))));
}

/** 失敗・延期の内容(開くと一覧)。 */
function problems(r) {
  const failures = r.failures ?? [];
  const deferred = r.deferred ?? [];
  if (failures.length === 0 && deferred.length === 0) return h('span', { class: 'muted' }, 'なし');
  return h('details', { class: 'problems' },
    h('summary', {}, [failures.length ? `失敗 ${failures.length}件` : null, deferred.length ? `延期 ${deferred.length}件` : null].filter(Boolean).join('・')),
    failures.length ? h('ul', {}, failures.map((f) => h('li', {},
      h('strong', {}, f.siteName ?? f.siteId), `(${STAGE_LABELS[f.stage] ?? f.stage}): `, f.reason))) : null,
    deferred.length ? h('ul', {}, deferred.map((d) => h('li', {},
      h('strong', {}, d.siteName ?? d.siteId), '(延期): ', d.reason))) : null);
}
