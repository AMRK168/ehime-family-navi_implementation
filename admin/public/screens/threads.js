// 2. やりとり: スレッドの一覧(未読を上に)と、メッセージ・返信。
import { api, emptyState, enc, h, jst, submissionBadge } from '../lib.js';
import { renderThread } from '../thread-view.js';

const FROM_SHORT = { operator: '運営', applicant: '申請者', system: '自動' };

/** 未読を上に、その中は最後のメッセージが新しい順。 */
export function sortThreads(threads) {
  return [...(threads ?? [])].sort((a, b) =>
    Number(b.unread) - Number(a.unread) || String(b.lastMessageAt ?? '').localeCompare(String(a.lastMessageAt ?? '')));
}

export async function render(root, route, ctx) {
  if (route.id) return renderDetail(root, route.id, ctx);
  const threads = sortThreads(await api('GET', '/threads'));
  const unread = threads.filter((t) => t.unread).length;
  root.replaceChildren(
    h('header', { class: 'page-head' },
      h('h1', {}, 'やりとり'),
      h('p', { class: 'lead' }, unread > 0 ? `未読のやりとりが ${unread} 件あります。` : '未読のやりとりはありません。')),
    threads.length === 0 ? emptyState('やりとりはまだありません') : h('ul', { class: 'thread-list' }, threads.map(threadItem)));
}

function threadItem(t) {
  const last = t.lastMessage;
  return h('li', { class: t.unread ? 'thread-item unread' : 'thread-item' },
    h('a', { href: `#/threads/${enc(t.threadId)}` },
      h('div', { class: 'thread-top' },
        t.unread ? h('span', { class: 'dot', title: '未読' }, '未読') : null,
        h('span', { class: 'thread-title' }, t.title ?? '(無題)'),
        submissionBadge(t.submissionStatus),
        h('time', { class: 'thread-time' }, jst(t.lastMessageAt))),
      last ? h('div', { class: 'thread-preview' }, `${FROM_SHORT[last.from] ?? ''}: ${last.body}`) : null));
}

async function renderDetail(root, id, ctx) {
  const threads = await api('GET', '/threads');
  const t = (threads ?? []).find((x) => x.threadId === id);
  const back = h('a', { href: '#/threads', class: 'back' }, '← やりとりの一覧へ');
  if (!t) {
    root.replaceChildren(back, emptyState('やりとりが見つかりませんでした'));
    return;
  }
  const box = h('div', { class: 'thread thread-large' }, h('p', { class: 'muted' }, '読み込み中…'));
  root.replaceChildren(
    back,
    h('header', { class: 'page-head' },
      h('h1', {}, t.title ?? '(無題)', ' ', submissionBadge(t.submissionStatus)),
      h('p', { class: 'lead' },
        h('a', { href: `#/submissions/${enc(id)}` }, '申請の内容を見る'),
        t.businessId ? `  ・事業者 ${t.businessId}` : null)),
    h('section', { class: 'card' }, box));
  await renderThread(box, id, { onChanged: ctx.refreshBadges });
  // 開いたので既読になった。左のメニューの未読の数を取り直す。
  ctx.refreshBadges();
}
