// 共通の部品: API の呼び出し、DOM の組み立て、表示の整形、お知らせ欄、確認のダイアログ。
// データは必ず textContent(文字のノード)で入れる。innerHTML は使わない。

const TOKEN = document.querySelector('meta[name="console-token"]')?.getAttribute('content') ?? '';

/** ローカルのサーバー経由で運営用 API を呼ぶ。成功なら data、失敗なら error.message を持つ Error を投げる。 */
export async function api(method, path, body) {
  const init = { method, headers: { 'X-Console-Token': TOKEN, Accept: 'application/json' } };
  if (body !== undefined) {
    init.headers['Content-Type'] = 'application/json';
    init.body = JSON.stringify(body);
  }
  let res;
  try {
    res = await fetch(`/api/admin${path}`, init);
  } catch {
    throw new Error('管理画面のサーバーに接続できませんでした。サーバーが動いているか確認してください');
  }
  let json = null;
  try {
    json = await res.json();
  } catch {
    // 本文が JSON でない
  }
  if (!res.ok) {
    const message = json?.error?.message ?? `通信に失敗しました(${res.status})`;
    const err = new Error(message);
    err.status = res.status;
    throw err;
  }
  return json?.data;
}

export const enc = encodeURIComponent;

/** 要素を作る。children の文字列は文字のノードとして入る。 */
export function h(tag, attrs, ...children) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs ?? {})) {
    if (v === undefined || v === null || v === false) continue;
    if (k === 'class') el.className = v;
    else if (k.startsWith('on') && typeof v === 'function') el.addEventListener(k.slice(2), v);
    else if (k === 'value') el.value = v;
    else if (k === 'checked' || k === 'disabled' || k === 'selected' || k === 'hidden') el[k] = Boolean(v);
    else el.setAttribute(k, v === true ? '' : String(v));
  }
  for (const c of children.flat(Infinity)) {
    if (c === null || c === undefined || c === false) continue;
    el.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return el;
}

// ---------- お知らせ欄 ----------

let flashArea = null;
export function setFlashArea(el) {
  flashArea = el;
}

/** 画面の上にお知らせを出す。kind は error / info / warn。 */
export function flash(text, kind = 'error') {
  if (!flashArea) return;
  const item = h('div', { class: `flash-item flash-${kind}`, role: kind === 'error' ? 'alert' : 'status' },
    h('span', {}, text),
    h('button', { class: 'flash-close', type: 'button', 'aria-label': '閉じる', onclick: () => item.remove() }, '×'));
  flashArea.append(item);
  if (kind !== 'error') setTimeout(() => item.remove(), 6000);
}

export function clearFlash() {
  flashArea?.replaceChildren();
}

/** ボタンの操作を包む: 実行中はボタンを止め、失敗はお知らせ欄に出す。 */
export async function run(button, fn) {
  if (button) button.disabled = true;
  try {
    return await fn();
  } catch (err) {
    flash(err instanceof Error ? err.message : String(err), 'error');
    return undefined;
  } finally {
    if (button && button.isConnected) button.disabled = false;
  }
}

// ---------- ダイアログ ----------

/** 確認のダイアログ。はい → true。danger は赤いボタンと警告の見た目。 */
export function confirmDialog({ title, message, okLabel = 'OK', danger = false, details = [] }) {
  return new Promise((resolveDialog) => {
    const dlg = document.getElementById('dialog');
    const ok = h('button', { type: 'button', class: danger ? 'btn btn-danger' : 'btn btn-primary' }, okLabel);
    const cancel = h('button', { type: 'button', class: 'btn' }, 'やめる');
    dlg.className = danger ? 'dialog dialog-danger' : 'dialog';
    dlg.replaceChildren(
      h('h2', {}, title),
      h('p', { class: 'dialog-message' }, message),
      details.length ? h('ul', { class: 'dialog-details' }, details.map((d) => h('li', {}, d))) : null,
      h('div', { class: 'dialog-actions' }, cancel, ok),
    );
    const done = (value) => {
      dlg.close();
      resolveDialog(value);
    };
    ok.addEventListener('click', () => done(true));
    cancel.addEventListener('click', () => done(false));
    dlg.oncancel = () => resolveDialog(false);
    dlg.showModal();
    cancel.focus();
  });
}

/** 内容を見せるだけのダイアログ。 */
export function showDialog(title, ...content) {
  const dlg = document.getElementById('dialog');
  const close = h('button', { type: 'button', class: 'btn btn-primary', onclick: () => dlg.close() }, '閉じる');
  dlg.className = 'dialog';
  dlg.oncancel = null;
  dlg.replaceChildren(h('h2', {}, title), ...content, h('div', { class: 'dialog-actions' }, close));
  dlg.showModal();
}

// ---------- 表示の整形 ----------

const JST_FORMAT = new Intl.DateTimeFormat('ja-JP', {
  timeZone: 'Asia/Tokyo', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hour12: false,
});

/** ISO の日時を JST の「2026/12/15 10:00」に。 */
export function jst(iso) {
  if (!iso) return '—';
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? String(iso) : JST_FORMAT.format(d);
}

const WEEKDAY_JA = ['日', '月', '火', '水', '木', '金', '土'];
const DAY_ORDER = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
const DAY_LABELS = { sun: '日', mon: '月', tue: '火', wed: '水', thu: '木', fri: '金', sat: '土' };

/** YYYY-MM-DD を「2026年12月5日(土)」に。 */
export function dateLabel(ymd) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(ymd ?? '');
  if (!m) return ymd ? String(ymd) : '—';
  const w = WEEKDAY_JA[new Date(`${ymd}T00:00:00Z`).getUTCDay()];
  return `${m[1]}年${Number(m[2])}月${Number(m[3])}日(${w})`;
}

export function periodLabel(start, end) {
  if (!start) return '—';
  if (!end || end === start) return dateLabel(start);
  return `${dateLabel(start)}〜${dateLabel(end)}`;
}

function slotsLabel(slots) {
  return (slots ?? []).map((s) => `${s.open}〜${s.close}`).join('、');
}

/** 開催時間。unknown → 時間未定、daily → 時間帯を「、」でつなぐ、weekly → 曜日ごと(月〜日)。 */
export function hoursLabel(hours) {
  if (!hours || hours.mode === 'unknown') return '時間未定';
  if (hours.mode === 'daily') return slotsLabel(hours.slots) || '時間未定';
  if (hours.mode === 'weekly') {
    return DAY_ORDER.map((d) => {
      const slots = hours.days?.[d] ?? [];
      return `${DAY_LABELS[d]} ${slots.length > 0 ? slotsLabel(slots) : '休み'}`;
    }).join(' / ');
  }
  return '時間未定';
}

/** 開催日の決め方(backend の recurrenceLabel と同じ)。 */
export function recurrenceLabel(r) {
  const days = (ws) => DAY_ORDER.filter((d) => (ws ?? []).includes(d)).map((d) => DAY_LABELS[d]).join('・');
  if (!r || r.type === 'daily') return '期間中毎日';
  if (r.type === 'weekly') return `毎週${days(r.weekdays)}曜`;
  if (r.type === 'biweekly') return `隔週${days(r.weekdays)}曜`;
  if (r.type === 'monthly') return `毎月${(r.weeks ?? []).map((w) => `第${w}`).join('・')}${days(r.weekdays)}曜`;
  if (r.type === 'dates') return `指定日(${(r.dates ?? []).length}日)`;
  return '期間中毎日';
}

/** 開催日の一覧(先頭8日まで + 件数)。 */
export function openDatesLabel(dates) {
  if (!Array.isArray(dates) || dates.length === 0) return '—';
  const head = dates.slice(0, 8).map(dateLabel).join('、');
  return dates.length > 8 ? `${head} ほか(全${dates.length}日)` : `${head}(全${dates.length}日)`;
}

/** 事前の予約。 */
export function reservationLabel(v) {
  if (v === true) return '必要';
  if (v === false) return '不要';
  return '未選択(旧い申請)';
}

/** お休み(曜日ごとの定休日 + 休みの日)。 */
export function closedLabel(draft) {
  const parts = [];
  if (draft?.hours?.mode === 'weekly') {
    const closed = DAY_ORDER.filter((d) => (draft.hours.days?.[d] ?? []).length === 0);
    if (closed.length > 0) parts.push(`毎週${closed.map((d) => DAY_LABELS[d]).join('・')}曜`);
  }
  for (const d of draft?.closedDates ?? []) parts.push(dateLabel(d));
  return parts.length > 0 ? parts.join('、') : 'なし';
}

export const PRICE_LABELS = {
  free: '体験無料',
  upTo1000: '〜1,000円',
  upTo3000: '〜3,000円',
  over3000: '3,000円〜',
  unknown: '料金不明',
};

export function priceLabel(band) {
  return band ? PRICE_LABELS[band] ?? String(band) : '未選択(旧い申請)';
}

export const SUBMISSION_STATUS = { received: '確認中', published: '掲載中', rejected: '見送り', approved: '承認済み' };
export const REQUEST_STATUS = { open: '確認中', applied: '反映済み', rejected: '見送り', answered: '回答済み' };
export const BUSINESS_STATUS = { active: '有効', suspended: '停止中', revoked: '失効' };

/** API の割合(パーセント、小数1桁。分母が0なら null)を「12.5%」に。 */
export function pct(v) {
  return v === null || v === undefined ? '—' : `${v}%`;
}

/** 状態の札。tone は CSS の色(received/published/rejected など)。 */
export function badge(label, tone) {
  return h('span', { class: `status status-${tone}` }, label);
}

export function submissionBadge(status) {
  return badge(SUBMISSION_STATUS[status] ?? status, status);
}

export function requestBadge(status) {
  return badge(REQUEST_STATUS[status] ?? status, `req-${status}`);
}

/** ゲスト ID などを先頭8文字に。 */
export function shortId(id) {
  return id && id.length > 8 ? `${id.slice(0, 8)}…` : id ?? '—';
}

/** 見出しと値の表(dl)。値が null / undefined の行は出さない。 */
export function infoList(rows) {
  return h('dl', { class: 'info' }, rows.filter((r) => r && r[1] !== undefined && r[1] !== null).map(([k, v]) => [
    h('dt', {}, k),
    h('dd', {}, v),
  ]));
}

/** 絞り込みのタブ(リンク)。 */
export function filterTabs(items, current, hrefOf) {
  return h('nav', { class: 'tabs' }, items.map(([value, label]) =>
    h('a', { href: hrefOf(value), class: value === current ? 'tab active' : 'tab' }, label)));
}

export function emptyState(text) {
  return h('p', { class: 'empty' }, text);
}
