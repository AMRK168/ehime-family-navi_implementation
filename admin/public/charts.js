// ダッシュボードの図。SVG を DOM の API(createElementNS)で組み立てる。ライブラリ・インラインのスタイルは使わない。
// 色や大きさは styles.css のクラスで決め、SVG には位置と大きさの属性だけを付ける。
import { h } from './lib.js';

const SVG_NS = 'http://www.w3.org/2000/svg';
const BAR_STEP = 10; // 1日の幅(viewBox の単位)
const BAR_WIDTH = 7;
const CHART_HEIGHT = 100;

/** SVG の要素を作る。children の文字列は文字のノードとして入る。 */
export function s(tag, attrs, ...children) {
  const el = document.createElementNS(SVG_NS, tag);
  for (const [k, v] of Object.entries(attrs ?? {})) {
    if (v === undefined || v === null || v === false) continue;
    el.setAttribute(k, String(v));
  }
  for (const c of children.flat(Infinity)) {
    if (c === null || c === undefined || c === false) continue;
    el.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return el;
}

/** YYYY-MM-DD → 12/5 */
function shortDate(ymd) {
  const m = /^\d{4}-(\d{2})-(\d{2})$/.exec(ymd ?? '');
  return m ? `${Number(m[1])}/${Number(m[2])}` : String(ymd ?? '');
}

/**
 * 日ごとの棒グラフ1つ。daily は [{date, ...}]、key はその中の数の項目。
 * summary は見出しの右に出す文字(合計など)。棒にマウスを載せると日付と数が出る(SVG の title)。
 */
export function dailyBars(daily, key, label, tone, summary) {
  const values = daily.map((d) => Number(d[key] ?? 0));
  const max = Math.max(0, ...values);
  const width = Math.max(1, daily.length) * BAR_STEP;
  const svg = s('svg', {
    class: 'chart-svg', viewBox: `0 0 ${width} ${CHART_HEIGHT}`, preserveAspectRatio: 'none',
    role: 'img', 'aria-label': `${label}(日ごと、最大 ${max})`,
  },
  s('line', { class: 'chart-grid', x1: 0, x2: width, y1: 0.5, y2: 0.5, 'vector-effect': 'non-scaling-stroke' }),
  s('line', { class: 'chart-base', x1: 0, x2: width, y1: CHART_HEIGHT - 0.5, y2: CHART_HEIGHT - 0.5, 'vector-effect': 'non-scaling-stroke' }),
  daily.map((d, i) => {
    const v = values[i];
    const barH = max === 0 ? 0 : Math.max(v > 0 ? 2 : 0, (v / max) * (CHART_HEIGHT - 4));
    const x = i * BAR_STEP + (BAR_STEP - BAR_WIDTH) / 2;
    // 0 の日もマウスで日付が分かるよう、透明な当たりの帯を置く。
    return s('g', {},
      s('title', {}, `${d.date}: ${v}`),
      s('rect', { class: 'chart-hit', x: i * BAR_STEP, y: 0, width: BAR_STEP, height: CHART_HEIGHT }),
      barH > 0 ? s('rect', { class: `chart-bar chart-${tone}`, x, y: CHART_HEIGHT - barH, width: BAR_WIDTH, height: barH }) : null);
  }));
  const first = daily[0]?.date;
  const mid = daily[Math.floor(daily.length / 2)]?.date;
  const last = daily.at(-1)?.date;
  return h('figure', { class: 'chart' },
    h('figcaption', { class: 'chart-head' },
      h('span', { class: `chart-key chart-key-${tone}` }, label),
      h('span', { class: 'chart-summary' }, summary)),
    h('div', { class: 'chart-body' },
      h('div', { class: 'chart-axis-y' }, h('span', {}, String(max)), h('span', {}, '0')),
      h('div', { class: 'chart-plot' }, svg,
        h('div', { class: 'chart-axis-x' }, h('span', {}, shortDate(first)), h('span', {}, shortDate(mid)), h('span', {}, shortDate(last))))));
}

/**
 * 横棒の一覧。rows は [{label, count}]、base は割合の分母(0 なら割合は出さない)。
 * 棒の長さは一番多い行を 100% にする。
 */
export function barList(rows, base, emptyText = 'まだ回答はありません') {
  if (rows.length === 0 || rows.every((r) => r.count === 0)) return h('p', { class: 'muted small' }, emptyText);
  const max = Math.max(1, ...rows.map((r) => r.count));
  return h('ul', { class: 'bar-list' }, rows.map((r) => {
    const pct = base > 0 ? Math.round((r.count / base) * 1000) / 10 : null;
    const fill = Math.round((r.count / max) * 1000) / 10;
    return h('li', { class: r.muted ? 'bar-row bar-row-muted' : 'bar-row' },
      h('span', { class: 'bar-label', title: r.label }, r.label),
      s('svg', { class: 'bar-svg', viewBox: '0 0 100 10', preserveAspectRatio: 'none', 'aria-hidden': 'true' },
        s('rect', { class: 'bar-bg', x: 0, y: 0, width: 100, height: 10 }),
        fill > 0 ? s('rect', { class: r.muted ? 'bar-fill bar-fill-muted' : 'bar-fill', x: 0, y: 0, width: fill, height: 10 }) : null),
      h('span', { class: 'bar-count' }, String(r.count), pct === null ? null : h('span', { class: 'bar-pct' }, `${pct}%`)));
  }));
}
