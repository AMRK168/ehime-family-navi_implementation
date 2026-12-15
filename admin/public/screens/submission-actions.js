// 申請の承認・見送りの入力欄(申請の詳細で使う)。
import { api, confirmDialog, dateLabel, enc, flash, h, infoList, run } from '../lib.js';

export const REJECT_TEMPLATES = [
  '開催日が確認できませんでした',
  '場所の情報が足りません',
  '親子向けの催しではないため',
  '内容を確認できませんでした。お電話でご連絡します',
];
const REASON_MAX = 500;
const NAME_MAX = 100;

function parseCoord(raw, label, min, max) {
  const v = Number(raw);
  if (!Number.isFinite(v) || v < min || v > max) throw new Error(`${label}は ${min}〜${max} の数で入力してください`);
  return v;
}

/** 承認: 新しい事業者として承認(事業者名)/ 既存の事業者に追加(一覧から選ぶ)。座標は任意。 */
export function approvePanel(submission, businesses, onDone) {
  const title = submission.eventDraft?.title ?? '';
  const active = (businesses ?? []).filter((b) => b.status === 'active');
  const group = `mode-${submission.submissionId}`;
  const newRadio = h('input', { type: 'radio', name: group, value: 'new', checked: true });
  const existingRadio = h('input', { type: 'radio', name: group, value: 'existing', disabled: active.length === 0 });
  const nameInput = h('input', { type: 'text', class: 'input', maxlength: NAME_MAX, value: `${title} の掲載者` });
  const select = h('select', { class: 'input', disabled: true },
    active.length === 0
      ? h('option', { value: '' }, '有効な事業者がありません')
      : active.map((b) => h('option', { value: b.businessId }, `${b.name}(${b.businessId})`)));
  const lat = h('input', { type: 'text', class: 'input input-short', inputmode: 'decimal', placeholder: '例: 33.8392' });
  const lng = h('input', { type: 'text', class: 'input input-short', inputmode: 'decimal', placeholder: '例: 132.7657' });
  const sync = () => {
    nameInput.disabled = !newRadio.checked;
    select.disabled = !existingRadio.checked || active.length === 0;
  };
  newRadio.addEventListener('change', sync);
  existingRadio.addEventListener('change', sync);

  const button = h('button', { type: 'button', class: 'btn btn-primary' }, '承認する');
  button.addEventListener('click', () => run(button, async () => {
    const body = {};
    if (existingRadio.checked) {
      if (!select.value) throw new Error('追加する事業者を選んでください');
      body.businessId = select.value;
    } else {
      const name = nameInput.value.trim();
      if (name.length > NAME_MAX) throw new Error(`事業者名は${NAME_MAX}字以内にしてください`);
      if (name) body.businessName = name;
    }
    const la = lat.value.trim();
    const ln = lng.value.trim();
    if (la || ln) {
      if (!la || !ln) throw new Error('座標は緯度と経度の両方を入力してください(どちらも空なら自動で取得します)');
      body.latitude = parseCoord(la, '緯度', -90, 90);
      body.longitude = parseCoord(ln, '経度', -180, 180);
    }
    const target = existingRadio.checked
      ? `既存の事業者「${select.selectedOptions[0]?.textContent ?? ''}」に追加`
      : `新しい事業者「${body.businessName ?? `${title} の掲載者`}」として承認`;
    const yes = await confirmDialog({
      title: 'この申請を承認しますか',
      message: '承認すると掲載が始まり、申請したアカウントに事業者の権限が付きます。',
      details: [target, body.latitude !== undefined ? `座標: ${body.latitude}, ${body.longitude}` : '座標: 場所の名前から自動で取得'],
      okLabel: '承認する',
    });
    if (!yes) return;
    const result = await api('POST', `/submissions/${enc(submission.submissionId)}/approve`, body);
    flash('承認しました。掲載を始めました', 'info');
    await onDone(result);
  }));

  return h('section', { class: 'card action-card' },
    h('h3', {}, '承認'),
    h('label', { class: 'radio' }, newRadio, '新しい事業者として承認'),
    h('div', { class: 'field indent' }, h('span', { class: 'field-label' }, '事業者名'), nameInput),
    h('label', { class: 'radio' }, existingRadio, '既存の事業者に追加'),
    h('div', { class: 'field indent' }, h('span', { class: 'field-label' }, '事業者'), select),
    h('p', { class: 'hint' }, '申請したアカウントがすでに有効な事業者のメンバーのときは、事業者を選ばなくてもその事業者に追加されます。'),
    h('div', { class: 'field-row' },
      h('div', { class: 'field' }, h('span', { class: 'field-label' }, '緯度(任意)'), lat),
      h('div', { class: 'field' }, h('span', { class: 'field-label' }, '経度(任意)'), lng)),
    h('p', { class: 'hint' }, '座標を空にすると、場所の名前から自動で取得します(取得できなければ座標なし)。'),
    h('div', { class: 'actions' }, button));
}

/** 承認の結果(承認の応答)。 */
export function approveResult(r) {
  return h('section', { class: 'card result-card' },
    h('h3', {}, '承認の結果'),
    r.endDateClamped ? h('p', { class: 'warn-box' }, `終了日を掲載期間の上限(${dateLabel(r.expiresAt)})に合わせました。申請者に伝わっています。`) : null,
    infoList([
      ['イベントID', r.eventId],
      ['事業者ID', `${r.businessId}(${r.businessCreated ? '新しく作成' : '既存の事業者'})`],
      ['掲載の期限', dateLabel(r.expiresAt)],
      ['終了日', dateLabel(r.endDate)],
      ['座標', r.latitude !== null && r.latitude !== undefined ? `${r.latitude}, ${r.longitude}` : 'なし(取得できませんでした)'],
    ]));
}

/** 見送り: 定型文から選ぶか、自由に書く。理由はスレッドで申請者に届く。 */
export function rejectPanel(submission, onDone) {
  const select = h('select', { class: 'input' },
    h('option', { value: '' }, '定型文を選ぶ…'),
    REJECT_TEMPLATES.map((t) => h('option', { value: t }, t)),
    h('option', { value: '__free' }, '自由に書く'));
  const reason = h('textarea', { class: 'input', rows: 3, maxlength: REASON_MAX, placeholder: '見送りの理由(1〜500字。申請者に届きます)' });
  select.addEventListener('change', () => {
    if (select.value === '__free') {
      reason.value = '';
      reason.focus();
    } else if (select.value) {
      reason.value = select.value;
    }
  });
  const button = h('button', { type: 'button', class: 'btn btn-danger' }, '見送る');
  button.addEventListener('click', () => run(button, async () => {
    const text = reason.value.trim();
    if (!text) throw new Error('見送りの理由を選ぶか、書いてください');
    if (text.length > REASON_MAX) throw new Error(`理由は${REASON_MAX}字以内にしてください`);
    const yes = await confirmDialog({
      title: 'この申請を見送りますか',
      message: '見送ると元に戻せません。次の理由が、やりとりで申請者に届きます。',
      details: [text],
      okLabel: '見送る',
      danger: true,
    });
    if (!yes) return;
    await api('POST', `/submissions/${enc(submission.submissionId)}/reject`, { reason: text });
    flash('見送りました', 'info');
    await onDone();
  }));
  return h('section', { class: 'card action-card' },
    h('h3', {}, '見送り'),
    h('div', { class: 'field' }, h('span', { class: 'field-label' }, '理由'), select),
    reason,
    h('div', { class: 'actions' }, button));
}
