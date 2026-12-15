// 5. 収集: 収集の実行の記録と、収集元サイトごとの最新の結果。
import { api, badge, emptyState, h, jst } from '../lib.js';

const RUN_LIMIT = 20;
const STAGE_LABELS = { permission: '許諾', robots: 'robots.txt', fetch: '取得', parse: '解析', extract: '抽出', save: '保存' };
const RESULT_LABELS = { success: '成功', skipped_unchanged: '変更なし', failed: '失敗', deferred: '延期' };
const PRIORITY_LABELS = { top: '毎日', high: '4日ごと', standard: '週1回', low: '2週ごと' };

export async function render(root) {
  const [runs, sites] = await Promise.all([api('GET', `/collection-runs?limit=${RUN_LIMIT}`), api('GET', '/source-sites')]);
  root.replaceChildren(
    h('header', { class: 'page-head' },
      h('h1', {}, '収集'),
      h('p', { class: 'lead' }, `AI によるイベント収集の実行の記録(新しい順に${RUN_LIMIT}件)と、収集元サイトごとの最新の結果です。`)),
    h('section', { class: 'card' },
      h('h3', {}, '実行の記録'),
      (runs ?? []).length === 0 ? emptyState('実行の記録はまだありません') : runsTable(runs)),
    h('section', { class: 'card' },
      h('h3', {}, `収集元サイト(${(sites ?? []).length})`),
      (sites ?? []).length === 0 ? emptyState('収集元サイトは登録されていません') : sitesTable(sites)));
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

function sitesTable(sites) {
  return h('table', { class: 'table table-compact' },
    h('thead', {}, h('tr', {},
      h('th', {}, 'サイト'),
      h('th', {}, '収集'),
      h('th', {}, '優先度'),
      h('th', {}, '最後に収集を完了'),
      h('th', {}, '最新の結果'),
      h('th', {}, '理由・件数'))),
    h('tbody', {}, sites.map((s) => {
      const lr = s.lastResult;
      return h('tr', { class: s.enabled ? null : 'row-muted' },
        h('td', {}, h('div', {}, s.name), h('div', { class: 'url' }, s.url)),
        h('td', {}, s.enabled ? badge('有効', 'published') : badge('無効', 'muted')),
        h('td', { class: 'nowrap' }, PRIORITY_LABELS[s.priority] ?? s.priority ?? '—',
          s.suggestedPriority && s.suggestedPriority !== s.priority ? h('div', { class: 'hint' }, `目安: ${PRIORITY_LABELS[s.suggestedPriority] ?? s.suggestedPriority}`) : null),
        h('td', { class: 'nowrap' }, jst(s.lastCollectedAt)),
        h('td', { class: 'nowrap' }, lr ? [badge(RESULT_LABELS[lr.status] ?? lr.status, `run-${lr.status}`), h('div', { class: 'hint' }, jst(lr.at))] : '—'),
        h('td', {}, lr ? resultDetail(lr) : '—'));
    })));
}

function resultDetail(lr) {
  const counts = [
    lr.extracted !== undefined ? `抽出 ${lr.extracted}` : null,
    lr.rejected !== undefined ? `除外 ${lr.rejected}` : null,
    lr.eventsAdded !== undefined ? `追加 ${lr.eventsAdded}` : null,
    lr.eventsUpdated !== undefined ? `更新 ${lr.eventsUpdated}` : null,
  ].filter(Boolean).join('・');
  return h('div', {}, lr.reason ? h('div', {}, lr.reason) : null, counts ? h('div', { class: 'hint' }, counts) : null);
}
