// 管理画面の設定(このPCのブラウザにだけ保存する)。
const START_KEY = 'ehime-admin.startDate';
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

/** 集計の開始日(実証実験の開始日。YYYY-MM-DD)。未設定なら null。 */
export function getStartDate() {
  const v = localStorage.getItem(START_KEY);
  return v && DATE_RE.test(v) ? v : null;
}

/** 空文字・null で解除。 */
export function setStartDate(value) {
  if (value && DATE_RE.test(value)) localStorage.setItem(START_KEY, value);
  else localStorage.removeItem(START_KEY);
}
