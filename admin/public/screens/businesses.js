// 4. 事業者: 一覧(名前・状態・メンバーの端末と最後の利用日時・イベント)、引き継ぎコードの発行、メンバーを外す、停止と再開。
import {
  api, badge, BUSINESS_STATUS, confirmDialog, emptyState, enc, flash, h, infoList, jst, run, shortId, showDialog,
} from '../lib.js';

/** 停止・再開の結果(画面を描き直しても見えるように、事業者 ID ごとに残す)。 */
const results = new Map();

export async function render(root, route, ctx) {
  const [businesses, submissions] = await Promise.all([api('GET', '/businesses'), api('GET', '/submissions')]);
  const titleOf = new Map((submissions ?? []).filter((s) => s.eventId).map((s) => [s.eventId, s.eventDraft?.title]));
  const rerender = () => render(root, route, ctx);
  const all = businesses ?? [];
  const active = all.filter((b) => b.status === 'active').length;
  root.replaceChildren(
    h('header', { class: 'page-head' },
      h('h1', {}, '事業者'),
      h('p', { class: 'lead' },
        `承認した掲載者の一覧です(有効 ${active} 件・停止中など ${all.length - active} 件)。端末を増やす・変えるときは引き継ぎコードを発行します。`)),
    all.length === 0
      ? emptyState('事業者はまだありません。申請を承認すると作られます')
      : h('div', { class: 'stack' }, all.map((b) => businessCard(b, titleOf, rerender))));
}

function businessCard(b, titleOf, rerender) {
  const isActive = b.status === 'active';
  const members = b.members ?? (b.memberUserIds ?? []).map((userId) => ({ userId, lastSeenAt: null }));
  const actions = h('div', { class: 'actions' });
  if (isActive) {
    const issue = h('button', { type: 'button', class: 'btn btn-primary' }, '引き継ぎコードを発行');
    const suspend = h('button', { type: 'button', class: 'btn btn-danger-outline' }, '停止');
    issue.addEventListener('click', () => run(issue, () => issueCode(b)));
    suspend.addEventListener('click', () => run(suspend, () => suspendBusiness(b, rerender)));
    actions.append(issue, suspend);
  } else {
    const reactivate = h('button', { type: 'button', class: 'btn btn-primary' }, '再開');
    reactivate.addEventListener('click', () => run(reactivate, () => reactivateBusiness(b, rerender)));
    actions.append(reactivate);
  }
  const result = results.get(b.businessId);

  return h('section', { class: isActive ? 'card' : 'card card-muted' },
    h('div', { class: 'card-head' },
      h('h3', {}, b.name ?? '(名前なし)'),
      badge(BUSINESS_STATUS[b.status] ?? b.status, `biz-${b.status}`)),
    result ? h('p', { class: 'result-line' }, result) : null,
    !isActive ? h('p', { class: 'warn-box' }, b.status === 'revoked'
      ? '失効しています(旧い停止)。掲載は非公開で、メンバーは外れています。再開すると、この事業者の申請をした端末をメンバーに戻し、掲載を公開に戻します。'
      : '停止中です。掲載はすべて非公開で、事業者は掲載管理を使えません。メンバーとデータは残っています。') : null,
    infoList([
      ['事業者ID', b.businessId],
      ['連絡先の電話', b.contactPhone ?? '—'],
      ['作成', jst(b.createdAt)],
      ['最後の利用', jst(b.lastActiveAt)],
      b.suspendedAt ? ['停止', jst(b.suspendedAt)] : null,
      b.revokedAt ? ['失効', jst(b.revokedAt)] : null,
    ]),
    h('h4', {}, `メンバーの端末(${members.length})`),
    members.length === 0
      ? h('p', { class: 'muted' }, 'メンバーはいません')
      : h('table', { class: 'table table-compact' },
        h('thead', {}, h('tr', {}, h('th', {}, '端末(ゲストID)'), h('th', {}, '最後の利用'), h('th', {}, ''))),
        h('tbody', {}, members.map((m) => memberRow(b, m, isActive, rerender)))),
    h('h4', {}, `イベント(${(b.eventIds ?? []).length})`),
    (b.eventIds ?? []).length === 0
      ? h('p', { class: 'muted' }, 'イベントはありません')
      : h('ul', { class: 'plain-list' }, b.eventIds.map((id) => h('li', {}, titleOf.get(id) ?? '(申請が見つかりません)', ' ', h('code', {}, id)))),
    actions);
}

function memberRow(b, m, isActive, rerender) {
  const remove = h('button', { type: 'button', class: 'btn btn-small' }, 'メンバーを外す');
  remove.addEventListener('click', () => run(remove, async () => {
    const yes = await confirmDialog({
      title: 'この端末をメンバーから外しますか',
      message: '外した端末では、この事業者の掲載管理ができなくなります。戻すときは引き継ぎコードを発行してください。',
      details: [`事業者: ${b.name}`, `端末: ${shortId(m.userId)}(最後の利用 ${jst(m.lastSeenAt)})`],
      okLabel: '外す',
      danger: true,
    });
    if (!yes) return;
    await api('DELETE', `/businesses/${enc(b.businessId)}/members/${enc(m.userId)}`);
    flash('メンバーを外しました', 'info');
    await rerender();
  }));
  return h('tr', {},
    h('td', {}, h('code', { title: m.userId }, shortId(m.userId))),
    h('td', {}, jst(m.lastSeenAt)),
    h('td', { class: 'right' }, isActive ? remove : null));
}

async function issueCode(b) {
  const yes = await confirmDialog({
    title: '引き継ぎコードを発行しますか',
    message: 'コードは1回だけ使え、発行から72時間で無効になります。事業者の本人確認をしてから伝えてください。',
    details: [`事業者: ${b.name}`],
    okLabel: '発行する',
  });
  if (!yes) return;
  const r = await api('POST', `/businesses/${enc(b.businessId)}/link-codes`);
  const code = h('div', { class: 'code-box' }, r.code);
  const copy = h('button', { type: 'button', class: 'btn' }, 'コピー');
  copy.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(r.code);
      copy.textContent = 'コピーしました';
    } catch {
      const range = document.createRange();
      range.selectNodeContents(code);
      getSelection()?.removeAllRanges();
      getSelection()?.addRange(range);
      copy.textContent = '選択しました(Ctrl+C でコピー)';
    }
  });
  showDialog('引き継ぎコード',
    h('p', {}, `事業者「${b.name}」の引き継ぎコードです。アプリの設定の「事業者の引き継ぎ」で入力してもらいます。`),
    h('div', { class: 'code-row' }, code, copy),
    infoList([['期限', `${jst(r.expiresAt)} まで(1回だけ使えます)`]]));
}

async function suspendBusiness(b, rerender) {
  const yes = await confirmDialog({
    title: 'この事業者を停止しますか',
    message: '掲載はすべて非公開になり、事業者は掲載管理を使えなくなります。メンバーとデータは残り、あとで再開できます。',
    details: [
      `事業者: ${b.name}(${b.businessId})`,
      `メンバー ${(b.memberUserIds ?? []).length} 台、イベント ${(b.eventIds ?? []).length} 件`,
      'この事業者とのやりとりに、停止の知らせが届きます',
    ],
    okLabel: '停止する',
    danger: true,
  });
  if (!yes) return;
  const r = await api('POST', `/businesses/${enc(b.businessId)}/suspend`);
  const text = `停止しました。非公開にした掲載 ${r?.listingsHidden ?? 0} 件(${jst(new Date().toISOString())})`;
  results.set(b.businessId, text);
  flash(`「${b.name}」を${text}`, 'info');
  await rerender();
}

async function reactivateBusiness(b, rerender) {
  const yes = await confirmDialog({
    title: 'この事業者を再開しますか',
    message: '再開すると、この事業者の掲載が公開に戻り、メンバーは掲載管理をまた使えるようになります(掲載の期間・取り下げはそのままです)。',
    details: [
      `事業者: ${b.name}(${b.businessId})`,
      `イベント ${(b.eventIds ?? []).length} 件`,
      (b.memberUserIds ?? []).length === 0
        ? 'メンバーがいないため、この事業者の申請をした端末をメンバーに戻します'
        : `メンバー ${(b.memberUserIds ?? []).length} 台はそのまま使えます`,
      'この事業者とのやりとりに、再開の知らせが届きます',
    ],
    okLabel: '再開する',
  });
  if (!yes) return;
  const r = await api('POST', `/businesses/${enc(b.businessId)}/reactivate`);
  const text = `再開しました。公開に戻した掲載 ${r?.listingsShown ?? 0} 件・メンバー ${(r?.memberUserIds ?? []).length} 台(${jst(new Date().toISOString())})`;
  results.set(b.businessId, text);
  flash(`「${b.name}」を${text}`, 'info');
  await rerender();
}
