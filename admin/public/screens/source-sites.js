// 収集の画面の「収集元サイト」: 一覧・追加・有効/無効・優先度・編集・削除(/admin/source-sites)。
import { api, badge, confirmDialog, emptyState, enc, flash, h, jst, run } from '../lib.js';

export const PRIORITY_LABELS = { top: '毎日', high: '4日ごと', standard: '週1', low: '2週ごと' };
const FETCH_LABELS = { feed: 'フィード(RSS・iCal など)', html: 'HTML のページ' };
const PERMISSION_LABELS = {
  public: '公開情報(誰でも見られる案内)',
  permitted: '許諾済み(サイトの運営者から許可を得た)',
  feed: '配信(サイトが配信しているフィード)',
};
const RESULT_LABELS = { success: '成功', skipped_unchanged: '変更なし', failed: '失敗', deferred: '延期' };
const NAME_MAX = 100;
const URL_MAX = 2000;
const NOTE_MAX = 1000;

/** 編集中のサイト(描き直しても開いたままにする)。 */
let editing = null;

function options(labels, current) {
  return Object.entries(labels).map(([v, label]) => h('option', { value: v, selected: v === current }, label));
}

/** http(s) の URL か。API でも確かめるが、送る前に分かる誤りはここで止める。 */
function validUrl(text) {
  try {
    const u = new URL(text);
    return u.protocol === 'https:' || u.protocol === 'http:';
  } catch {
    return false;
  }
}

function field(label, control, hint) {
  return h('label', { class: 'field' }, h('span', { class: 'field-label' }, label), control, hint ? h('span', { class: 'hint' }, hint) : null);
}

/** 収集元サイトの一覧(行ごとの操作つき)。 */
export function sitesCard(sites, rerender) {
  return h('section', { class: 'card' },
    h('h3', {}, `収集元サイト(${sites.length})`),
    sites.length === 0 ? emptyState('収集元サイトは登録されていません') : h('table', { class: 'table table-compact table-sites' },
      h('thead', {}, h('tr', {},
        h('th', {}, 'サイト'),
        h('th', {}, '収集'),
        h('th', {}, '優先度'),
        h('th', {}, '最後に収集を完了'),
        h('th', {}, '最新の結果'),
        h('th', {}, '理由・件数'),
        h('th', {}, ''))),
      h('tbody', {}, sites.flatMap((s) => siteRows(s, rerender)))));
}

function siteRows(s, rerender) {
  const lr = s.lastResult;
  const toggle = h('button', { type: 'button', class: 'btn btn-small' }, s.enabled ? '無効にする' : '有効にする');
  toggle.addEventListener('click', () => run(toggle, async () => {
    await api('PUT', `/source-sites/${enc(s.siteId)}`, { enabled: !s.enabled });
    flash(`「${s.name}」の収集を${s.enabled ? '無効' : '有効'}にしました`, 'info');
    await rerender();
  }));
  const priority = h('select', { class: 'input input-tiny', 'aria-label': '優先度' }, options(PRIORITY_LABELS, s.priority));
  priority.addEventListener('change', () => run(priority, async () => {
    try {
      await api('PUT', `/source-sites/${enc(s.siteId)}`, { priority: priority.value });
      flash(`「${s.name}」の優先度を${PRIORITY_LABELS[priority.value]}にしました`, 'info');
      await rerender();
    } catch (err) {
      priority.value = s.priority;
      throw err;
    }
  }));
  const edit = h('button', { type: 'button', class: 'btn btn-small' }, editing === s.siteId ? '編集をやめる' : '編集');
  edit.addEventListener('click', () => {
    editing = editing === s.siteId ? null : s.siteId;
    rerender();
  });
  const del = h('button', { type: 'button', class: 'btn btn-small btn-danger-outline' }, '削除');
  del.addEventListener('click', () => run(del, async () => {
    const yes = await confirmDialog({
      title: 'この収集元サイトを削除しますか',
      message: '収集元サイトを削除します。すでに集めたイベントは残ります',
      details: [`サイト: ${s.name}`, s.url],
      okLabel: '削除する',
      danger: true,
    });
    if (!yes) return;
    await api('DELETE', `/source-sites/${enc(s.siteId)}`);
    if (editing === s.siteId) editing = null;
    flash(`「${s.name}」を削除しました`, 'info');
    await rerender();
  }));

  const row = h('tr', { class: s.enabled ? null : 'row-muted' },
    h('td', {},
      h('div', {}, s.name),
      h('div', { class: 'url' }, s.url),
      h('div', { class: 'hint' }, `${FETCH_LABELS[s.fetchType] ?? s.fetchType}・${PERMISSION_LABELS[s.permissionType] ?? s.permissionType}`),
      s.permissionNote ? h('div', { class: 'hint prewrap' }, s.permissionNote) : null),
    h('td', { class: 'nowrap' }, s.enabled ? badge('有効', 'published') : badge('無効', 'muted'), h('div', {}, toggle)),
    h('td', { class: 'nowrap' }, priority,
      s.suggestedPriority && s.suggestedPriority !== s.priority
        ? h('div', { class: 'hint' }, `目安: ${PRIORITY_LABELS[s.suggestedPriority] ?? s.suggestedPriority}`) : null),
    h('td', { class: 'nowrap' }, jst(s.lastCollectedAt)),
    h('td', { class: 'nowrap' }, lr ? [badge(RESULT_LABELS[lr.status] ?? lr.status, `run-${lr.status}`), h('div', { class: 'hint' }, jst(lr.at))] : '—'),
    h('td', {}, lr ? resultDetail(lr) : '—'),
    h('td', { class: 'row-actions' }, edit, del));
  if (editing !== s.siteId) return [row];
  return [row, h('tr', { class: 'edit-row' }, h('td', { colspan: 7 }, editForm(s, rerender)))];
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

/** 名前・URL・許諾のメモの編集。 */
function editForm(s, rerender) {
  const name = h('input', { type: 'text', class: 'input', maxlength: NAME_MAX, value: s.name ?? '', required: true });
  const url = h('input', { type: 'url', class: 'input', maxlength: URL_MAX, value: s.url ?? '', required: true });
  const note = h('textarea', { class: 'input', rows: 2, maxlength: NOTE_MAX }, s.permissionNote ?? '');
  const save = h('button', { type: 'submit', class: 'btn btn-primary btn-small' }, '保存');
  const cancel = h('button', { type: 'button', class: 'btn btn-small' }, 'やめる');
  cancel.addEventListener('click', () => {
    editing = null;
    rerender();
  });
  const form = h('form', { class: 'site-form site-form-inline' },
    h('div', { class: 'form-grid' },
      field('名前', name),
      field('URL', url, 'URL を変えると、次の収集で必ず取り直します')),
    field('許諾のメモ', note),
    h('div', { class: 'actions' }, cancel, save));
  form.addEventListener('submit', (ev) => {
    ev.preventDefault();
    const body = { name: name.value.trim(), url: url.value.trim(), permissionNote: note.value.trim() };
    if (!body.name) return flash('名前を入力してください', 'warn');
    if (!validUrl(body.url)) return flash('URL は http:// か https:// で始まる形で入力してください', 'warn');
    return run(save, async () => {
      await api('PUT', `/source-sites/${enc(s.siteId)}`, body);
      editing = null;
      flash(`「${body.name}」を保存しました`, 'info');
      await rerender();
    });
  });
  return form;
}

/** 「収集元サイトを追加」のフォーム。open なら開いた状態で出す。 */
export function addSiteCard(rerender, open) {
  const name = h('input', { type: 'text', class: 'input', maxlength: NAME_MAX, required: true, placeholder: '例: ○○市 イベントカレンダー' });
  const url = h('input', { type: 'url', class: 'input', maxlength: URL_MAX, required: true, placeholder: 'https://' });
  const fetchType = h('select', { class: 'input' }, options(FETCH_LABELS, 'html'));
  const permissionType = h('select', { class: 'input' }, h('option', { value: '' }, '選んでください'), options(PERMISSION_LABELS, ''));
  const note = h('textarea', { class: 'input', rows: 3, maxlength: NOTE_MAX, placeholder: '許諾を得た日・相手・条件、利用規約の該当箇所など' });
  const priority = h('select', { class: 'input' }, options(PRIORITY_LABELS, 'standard'));
  const enabled = h('input', { type: 'checkbox', checked: true });
  const submit = h('button', { type: 'submit', class: 'btn btn-primary' }, '追加する');
  const form = h('form', { class: 'site-form' },
    h('div', { class: 'form-grid' },
      field('名前', name),
      field('URL', url, 'http:// か https:// で始まる URL'),
      field('取得の方法', fetchType),
      field('許諾の区分', permissionType, '許諾の区分。無許諾のサイトは登録しないでください'),
      field('優先度(収集の間隔)', priority),
      h('label', { class: 'check check-field' }, enabled, '登録したらすぐ収集の対象にする(有効)')),
    field('許諾のメモ', note),
    h('div', { class: 'actions' }, submit));
  form.addEventListener('submit', (ev) => {
    ev.preventDefault();
    const body = {
      name: name.value.trim(),
      url: url.value.trim(),
      fetchType: fetchType.value,
      permissionType: permissionType.value,
      permissionNote: note.value.trim(),
      priority: priority.value,
      enabled: enabled.checked,
    };
    if (!body.name) return flash('名前を入力してください', 'warn');
    if (!validUrl(body.url)) return flash('URL は http:// か https:// で始まる形で入力してください', 'warn');
    if (!body.permissionType) return flash('許諾の区分を選んでください。無許諾のサイトは登録できません', 'warn');
    return run(submit, async () => {
      const created = await api('POST', '/source-sites', body);
      flash(`収集元サイト「${created?.name ?? body.name}」を追加しました`, 'info');
      await rerender();
    });
  });
  return h('details', { class: 'card add-card', open: open || null },
    h('summary', {}, '収集元サイトを追加'),
    h('p', { class: 'hint' }, '集めてよいと確認できたサイトだけを登録します。追加すると、次の収集から対象になります(有効のとき)。'),
    form);
}
