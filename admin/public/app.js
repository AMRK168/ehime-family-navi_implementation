// 運営の管理画面の入口: URL のハッシュ(#/submissions など)で画面を切り替える。
import { api, clearFlash, flash, h, setFlashArea } from './lib.js';
import * as businesses from './screens/businesses.js';
import * as collection from './screens/collection.js';
import * as dashboard from './screens/dashboard.js';
import * as guests from './screens/guests.js';
import * as requests from './screens/requests.js';
import * as submissions from './screens/submissions.js';
import * as threads from './screens/threads.js';

const SCREENS = { dashboard, guests, submissions, threads, requests, businesses, collection };
const DEFAULT_SCREEN = 'dashboard';

const view = document.getElementById('view');
setFlashArea(document.getElementById('flash'));

/** #/name/id?query を分ける。 */
function parseRoute() {
  const raw = location.hash.replace(/^#\/?/, '');
  const [pathPart, queryPart = ''] = raw.split('?');
  const [name, ...rest] = pathPart.split('/').filter(Boolean);
  let id = null;
  try {
    id = rest.length ? decodeURIComponent(rest.join('/')) : null;
  } catch {
    id = null;
  }
  return { name: SCREENS[name] ? name : DEFAULT_SCREEN, id, query: new URLSearchParams(queryPart) };
}

function setBadge(name, count) {
  const el = document.querySelector(`[data-badge="${name}"]`);
  if (!el) return;
  el.textContent = count > 99 ? '99+' : String(count);
  el.hidden = !(count > 0);
}

/** 左のメニューの数(確認中の申請・未読のやりとり・確認中の変更の申請)。失敗しても画面は止めない。 */
let badgeTimer = null;
function refreshBadges() {
  clearTimeout(badgeTimer);
  badgeTimer = setTimeout(async () => {
    try {
      const [subs, ths, reqs] = await Promise.all([
        api('GET', '/submissions?status=received'),
        api('GET', '/threads'),
        api('GET', '/requests?status=open'),
      ]);
      setBadge('submissions', (subs ?? []).length);
      setBadge('threads', (ths ?? []).filter((t) => t.unread).length);
      // 旧い相談は数えない(「変更の申請」の画面の「旧い相談」で閉じる)。
      setBadge('requests', (reqs ?? []).filter((r) => r.type === 'change').length);
    } catch {
      // 数の取得に失敗しても、各画面のエラー表示に任せる
    }
  }, 100);
}

const ctx = { flash: (text, kind) => flash(text, kind), refreshBadges };

let renderSeq = 0;
async function renderRoute() {
  const route = parseRoute();
  const seq = ++renderSeq;
  clearFlash();
  for (const a of document.querySelectorAll('.nav a')) {
    a.classList.toggle('active', a.dataset.route === route.name);
  }
  view.replaceChildren(h('p', { class: 'loading' }, '読み込み中…'));
  try {
    await SCREENS[route.name].render(view, route, ctx);
  } catch (err) {
    if (seq !== renderSeq) return;
    view.replaceChildren(h('div', { class: 'empty' }, '表示できませんでした。下のボタンで読み込み直してください。'),
      h('button', { type: 'button', class: 'btn', onclick: () => renderRoute() }, '読み込み直す'));
    flash(err instanceof Error ? err.message : String(err), 'error');
  }
  refreshBadges();
}

document.getElementById('reload').addEventListener('click', () => renderRoute());
window.addEventListener('hashchange', () => renderRoute());
if (!location.hash) history.replaceState(null, '', `#/${DEFAULT_SCREEN}`);
renderRoute();
