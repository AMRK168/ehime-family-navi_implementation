// スレッド(申請1件ごとの1対1のやりとり)の表示と返信。申請の詳細と「やりとり」の両方で使う。
// 運営は右・申請者は左・自動の知らせは中央。確認中の変更の申請のメッセージには「反映」「見送り」を出す。
import { api, enc, flash, h, jst, run } from './lib.js';

const MESSAGE_MAX = 1000;
const NOTE_MAX = 500;
const FROM_LABELS = { operator: '運営', applicant: '申請者・事業者', system: '自動の知らせ' };

/**
 * container にスレッドを描く。onChanged は送信・反映などのあと(一覧の未読の印などを取り直す用)。
 * GET /admin/threads/{id}/messages は、同時に運営の既読を付ける。
 */
export async function renderThread(container, threadId, options = {}) {
  const [messages, openRequests] = await Promise.all([
    api('GET', `/threads/${enc(threadId)}/messages`),
    api('GET', '/requests?status=open'),
  ]);
  // ボタンを出すのは変更の申請だけ。旧い相談は「変更の申請」の画面の「旧い相談」で閉じる。
  const open = new Map((openRequests ?? []).map((r) => [r.requestId, r]));
  const reload = async () => {
    await renderThread(container, threadId, options);
    options.onChanged?.();
  };

  const list = h('div', { class: 'messages' },
    (messages ?? []).length === 0
      ? h('p', { class: 'empty' }, 'メッセージはまだありません')
      : messages.map((m) => messageBubble(m, open, reload)));
  container.replaceChildren(list, replyForm(threadId, reload));
  list.scrollTop = list.scrollHeight;
}

function messageBubble(m, open, reload) {
  const from = FROM_LABELS[m.from] ? m.from : 'system';
  const pending = m.kind === 'request' && m.requestId ? open.get(m.requestId) : undefined;
  const request = pending?.type === 'change' ? pending : undefined;
  const oldConsult = pending && pending.type !== 'change';
  return h('div', { class: `msg msg-${from}` },
    h('div', { class: 'msg-meta' },
      h('span', { class: 'msg-from' }, FROM_LABELS[from]),
      m.kind === 'request' ? h('span', { class: 'msg-kind' }, oldConsult ? '旧い相談' : '変更の申請') : null,
      h('time', {}, jst(m.createdAt))),
    h('div', { class: 'msg-body' }, m.body),
    request ? requestActions(request, reload) : null,
    oldConsult ? h('div', { class: 'msg-done' }, '返事はこのやりとりで送ってください。閉じるのは「変更の申請」の「旧い相談」から') : null,
    m.kind === 'request' && m.requestId && !pending ? h('div', { class: 'msg-done' }, '処理済み') : null);
}

/** 確認中の変更の申請・相談への「反映(回答済み)」「見送り」。ひとことは任意。 */
export function requestActions(request, onDone) {
  const note = h('input', { type: 'text', maxlength: NOTE_MAX, placeholder: 'ひとこと(任意。申請者に届きます)', class: 'input' });
  const approveLabel = request.type === 'change' ? '反映' : '回答済み';
  const act = (button, action) => run(button, async () => {
    const text = note.value.trim();
    const body = text ? { note: text } : {};
    await api('POST', `/requests/${enc(request.requestId)}/${action}`, body);
    flash(action === 'approve' ? `${approveLabel}にしました` : '見送りました', 'info');
    await onDone?.();
  });
  const approveBtn = h('button', { type: 'button', class: 'btn btn-primary btn-small' }, approveLabel);
  const rejectBtn = h('button', { type: 'button', class: 'btn btn-small' }, '見送り');
  approveBtn.addEventListener('click', () => act(approveBtn, 'approve'));
  rejectBtn.addEventListener('click', () => act(rejectBtn, 'reject'));
  return h('div', { class: 'request-actions' }, note, approveBtn, rejectBtn);
}

function replyForm(threadId, reload) {
  const text = h('textarea', { rows: 3, maxlength: MESSAGE_MAX, class: 'input', placeholder: '返信を書く(1000字まで)' });
  const count = h('span', { class: 'counter' }, `0 / ${MESSAGE_MAX}`);
  text.addEventListener('input', () => {
    count.textContent = `${text.value.length} / ${MESSAGE_MAX}`;
  });
  const send = h('button', { type: 'submit', class: 'btn btn-primary' }, '送信');
  const form = h('form', { class: 'reply' },
    h('label', { class: 'reply-label' }, '運営からの返信'),
    text,
    h('div', { class: 'reply-foot' },
      h('span', { class: 'hint' }, 'お客様などの個人情報は書かないでください'),
      count,
      send));
  form.addEventListener('submit', (ev) => {
    ev.preventDefault();
    const body = text.value.trim();
    if (body === '') {
      flash('返信の内容を入力してください', 'warn');
      return;
    }
    if (body.length > MESSAGE_MAX) {
      flash(`返信は${MESSAGE_MAX}字以内にしてください`, 'warn');
      return;
    }
    run(send, async () => {
      await api('POST', `/threads/${enc(threadId)}/messages`, { body });
      flash('返信を送りました', 'info');
      await reload();
    });
  });
  return form;
}
