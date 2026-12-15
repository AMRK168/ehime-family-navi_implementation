import { CHILD_AGE_BANDS, MUNICIPALITIES, MUNICIPALITY_NAMES } from './constants.js';
import { daysBetween, eventSpan, jstDateOf } from './dates.js';
import { PRICE_POINTS } from './price.js';
import { nextOpenDay } from './schedule.js';
import type { EventRecord, Reservation, UserAttributes, Visit } from './types.js';

// おすすめのスコアリング(requirements.md D5・15章)。外部のAIは使わない、説明できるルールと集計だけの純粋関数。
//
// 理由: 実験の問い Q2「おすすめは有効か」を、推薦のたびに結果が変わる仕組みでは検証できない。
// また利用者の属性・参加履歴を外部サービスに送らずに済む。意味の近さ(埋め込み)を足す場合も、
// この計算にスコアを1項目足す形にできる。重みは実験開始時点の暫定値で、ファネル(Q2)を見て見直す。

/** 満点100の内訳。このほかに料金の補助点(最大5点。price.ts の PRICE_POINTS)を足す。 */
export const WEIGHTS = {
  proximity: 25, // 開催日の近さ
  completeness: 10, // 情報の完全度
  userSubmitted: 8, // 承認済みユーザー掲載(Q3 の目的)
  interest: 15, // 利用者が選んだ興味カテゴリ
  family: 12, // 子どもの有無・年齢帯
  locality: 8, // お住まいの市町
  history: 18, // 過去の参加(来訪・予約)の傾向
  agePrior: 4, // 年代別の傾向(弱い事前の目安)
} as const;

const PROXIMITY_HALF_LIFE_DAYS = 10;
/** これを超える期間の開催中イベントは「長期」とみなし、近さの点を LONG_RUNNING_FACTOR 倍にする。 */
export const LONG_RUNNING_DAYS = 7;
export const LONG_RUNNING_FACTOR = 0.4;
const PARTIAL_COMPLETENESS_SCORE = 3;
/** 参加履歴は古いほど弱める。 */
const HISTORY_HALF_LIFE_DAYS = 60;
const HISTORY_WINDOW_DAYS = 365;
/** 来訪の記録は予約より強い意思表示。 */
const VISIT_WEIGHT = 3;
const RESERVATION_WEIGHT = 2;
/** 履歴の重みの合計がこれ未満のうちは、傾向を割り引く(1〜2件で決めつけない)。 */
const HISTORY_FULL_CONFIDENCE_WEIGHT = 6;

// ---------- テーマ(イベントの内容を粗くとらえる語彙) ----------

/** 本文中の語からテーマを判定する表。1文字の語は誤一致(例: 「松山」の「山」)が多いので使わない。 */
const THEME_KEYWORDS: Record<string, readonly string[]> = {
  family: ['親子', '子ども', 'こども', '子供', 'キッズ', 'ファミリー', '家族', '幼児', '園児', '赤ちゃん', 'ベビー', '離乳食', '小学生', '未就学', 'ちびっこ'],
  outdoor: ['公園', '自然', 'ハイキング', 'ウォーキング', 'キャンプ', '海岸', '海水浴', '登山', '紅葉', '農園', '収穫', '里山', 'イルミネーション'],
  food: ['マルシェ', 'グルメ', '料理', '試食', '物産', '給食', 'お魚', '農業まつり', '酒', '食べ'],
  art: ['展示', '展覧', '企画展', '美術', '博物館', '資料館', '記念館', 'ミュージアム', '歴史', '文化祭', '芸術', 'コレクション'],
  music: ['コンサート', '音楽', 'ライブ', '演奏', 'ピアノ', 'ジャズ'],
  sports: ['マラソン', '駅伝', 'スポーツ', 'ランニング', 'トライアスロン', '運動会'],
  craft: ['工作', 'ものづくり', '体験', '教室', 'ワークショップ', '講座'],
  festival: ['まつり', '祭', 'フェスタ', 'フェスティバル', '花火'],
};

/** カテゴリ → テーマ。 */
const CATEGORY_THEME: Record<string, string> = {
  festival: 'festival', exhibition: 'art', experience: 'craft', market: 'food', performance: 'music',
  workshop: 'craft', nature: 'outdoor', food: 'food', sports: 'sports',
};

/** 子どもの年齢帯 → イベント本文に出やすい語。「親子」は年齢を絞らないので入れない(親子向けは family テーマで別に加点)。 */
const CHILD_BAND_KEYWORDS: Record<(typeof CHILD_AGE_BANDS)[number], readonly string[]> = {
  '0-3': ['赤ちゃん', '乳幼児', 'ベビー', '離乳食', '0歳', '1歳', '2歳', '3歳'],
  '4-6': ['幼児', '未就学', '園児', '4歳', '5歳', '6歳'],
  '7-12': ['小学生', '小学', 'キッズ', '子ども', 'こども', 'ちびっこ'],
  '13-18': ['中学生', '高校生', 'ジュニア', '青少年'],
};

/**
 * 年代ごとの傾向の目安(弱い事前知識)。実際の傾向は参加履歴(history)で上書きされる。
 * 属性をまったく反映しない状態を避けるための暫定値で、データが取れたら見直す前提。
 */
const AGE_PRIOR_THEMES: Record<string, readonly string[]> = {
  '10s': ['sports', 'music', 'festival'],
  '20s': ['music', 'food', 'festival', 'outdoor'],
  '30s': ['family', 'food', 'craft'],
  '40s': ['family', 'outdoor', 'craft'],
  '50s': ['art', 'outdoor', 'food'],
  '60s+': ['art', 'outdoor', 'music'],
};

function eventText(e: Pick<EventRecord, 'title' | 'description' | 'locationName'>): string {
  return `${e.title} ${e.description ?? ''} ${e.locationName ?? ''}`.normalize('NFKC');
}

/** イベントのテーマ集合。`cat:<category>` と `th:<theme>` を含む。 */
export function themesOf(e: Pick<EventRecord, 'title' | 'description' | 'locationName' | 'category'>): Set<string> {
  const out = new Set<string>();
  if (e.category) {
    out.add(`cat:${e.category}`);
    const mapped = CATEGORY_THEME[e.category];
    if (mapped) out.add(`th:${mapped}`);
  }
  const text = eventText(e);
  for (const [theme, words] of Object.entries(THEME_KEYWORDS)) {
    if (words.some((w) => text.includes(w))) out.add(`th:${theme}`);
  }
  return out;
}

/** 文字列に含まれる市町の識別子(最初に見つかったもの)。無ければ null。市名の「市」「町」を省いた表記にも一致する。 */
export function municipalityFromText(text: string): (typeof MUNICIPALITIES)[number] | null {
  const t = text.normalize('NFKC');
  for (const slug of MUNICIPALITIES) {
    const name = MUNICIPALITY_NAMES[slug];
    if (t.includes(name) || t.includes(name.replace(/[市町]$/, ''))) return slug;
  }
  return null;
}

// ---------- 利用者の特徴 ----------

export interface Profile {
  interests: readonly string[];
  hasChildren: boolean;
  childBands: readonly string[];
  ageBand: string | null;
  municipality: string | null;
}

export function profileOf(attrs: UserAttributes | null | undefined): Profile {
  return {
    interests: attrs?.interestCategories ?? [],
    hasChildren: (attrs?.familyComposition?.children ?? 0) > 0,
    childBands: attrs?.familyComposition?.childAgeBands ?? [],
    ageBand: attrs?.ageBand ?? null,
    municipality: attrs?.municipality ?? null,
  };
}

/** 属性が何も入力されていないか(入力が無ければ、属性による加点は一切しない)。 */
export function hasAnyAttribute(p: Profile): boolean {
  return p.interests.length > 0 || p.hasChildren || p.ageBand !== null || p.municipality !== null;
}

export interface Affinity {
  /** テーマごとの、履歴に占める割合(0〜1)。 */
  share: Map<string, number>;
  /** 履歴の信頼度(0〜1)。履歴が少ないうちは小さい。 */
  confidence: number;
  /** 除外する(来訪済み、または予約中の)イベントID。 */
  seen: Set<string>;
}

/**
 * 来訪記録と有効な予約から、テーマごとの好みを集計する。
 * 新しい履歴ほど重く(半減期60日)、来訪は予約より重い。1年より前は使わない。
 * 履歴のイベントがすでに無い(終了後に削除された等)場合は、そのイベントの好みは数えない。
 */
export function affinityOf(
  visits: readonly Visit[],
  reservations: readonly Reservation[],
  eventsById: ReadonlyMap<string, EventRecord>,
  today: string,
): Affinity {
  const seen = new Set<string>();
  const sums = new Map<string, number>();
  let total = 0;

  const add = (eventId: string, at: string, base: number): void => {
    const e = eventsById.get(eventId);
    const date = jstDateOf(at);
    if (!e || !date) return;
    const age = Math.max(0, daysBetween(date, today));
    if (age > HISTORY_WINDOW_DAYS) return;
    const w = base * 0.5 ** (age / HISTORY_HALF_LIFE_DAYS);
    total += w;
    for (const theme of themesOf(e)) sums.set(theme, (sums.get(theme) ?? 0) + w);
  };

  for (const v of visits) {
    seen.add(v.eventId);
    add(v.eventId, v.visitedAt, VISIT_WEIGHT);
  }
  for (const r of reservations) {
    if (r.status !== 'active') continue;
    seen.add(r.eventId);
    add(r.eventId, r.createdAt, RESERVATION_WEIGHT);
  }

  const share = new Map<string, number>();
  if (total > 0) for (const [theme, sum] of sums) share.set(theme, sum / total);
  return { share, confidence: Math.min(1, total / HISTORY_FULL_CONFIDENCE_WEIGHT), seen };
}

// ---------- スコア ----------

export interface Scored {
  score: number;
  /** 利用者に見せる推薦の理由(寄与の大きい順、最大2つ)。 */
  reasons: string[];
}

interface Reason {
  text: string;
  points: number;
}

/** 1件のスコア。today は JST の YYYY-MM-DD。 */
export function scoreEvent(e: EventRecord, today: string, profile: Profile, affinity: Affinity): Scored {
  let score = 0;
  const reasons: Reason[] = [];
  const themes = themesOf(e);
  const text = eventText(e);

  // 開催日の近さ(今日・開催中は満点、以降は10日ごとに半減)。
  // ただし、すでに始まっていて開催期間が1週間を超えるもの(長期の展示など)は4割にする。
  // 満点のままだと、何か月も続く展示が近日の催しより常に上に並び、終わったイベントを勧めているように見えた(2026-12-01 の指摘)。
  // 近さは「次の開催日」で測る(今日がお休みなら、次に開いている日。business_listing_spec_v2.md 3.4)。
  const span = eventSpan(e.startDate, e.endDate);
  const next = span ? nextOpenDay(e, today) : null;
  if (span && next) {
    const started = span.start <= today;
    const daysUntil = daysBetween(today, next);
    const longRunning = started && daysBetween(span.start, span.end) > LONG_RUNNING_DAYS;
    const p = WEIGHTS.proximity * 0.5 ** (daysUntil / PROXIMITY_HALF_LIFE_DAYS) * (longRunning ? LONG_RUNNING_FACTOR : 1);
    score += p;
    if (daysUntil <= 7) reasons.push({ text: daysUntil === 0 ? '開催中' : 'もうすぐ開催', points: p * 0.4 });
  }
  score += e.completeness === 'full' ? WEIGHTS.completeness : PARTIAL_COMPLETENESS_SCORE;
  if (e.source === 'user_submitted') score += WEIGHTS.userSubmitted;
  // 料金(補助。利用者には見せず、理由にも出さない)。最大でも興味カテゴリの一致の3分の1(price.ts)。
  score += PRICE_POINTS[e.priceBand ?? 'unknown'];

  // 興味カテゴリ: カテゴリが一致なら満点、近いテーマなら6割。
  if (profile.interests.length > 0) {
    const direct = e.category !== null && profile.interests.includes(e.category);
    const related = !direct && profile.interests.some((i) => CATEGORY_THEME[i] && themes.has(`th:${CATEGORY_THEME[i]}`));
    const p = direct ? WEIGHTS.interest : related ? WEIGHTS.interest * 0.6 : 0;
    if (p > 0) {
      score += p;
      reasons.push({ text: '興味のあるジャンル', points: p });
    }
  }

  // 子どもの有無・年齢帯。年齢帯に合う語があれば満点、親子向けなら6割、体験・教室系なら25%。
  if (profile.hasChildren) {
    const bandMatch = profile.childBands.some((b) => (CHILD_BAND_KEYWORDS as Record<string, readonly string[]>)[b]?.some((w) => text.includes(w)));
    const familyTheme = themes.has('th:family');
    const p = bandMatch ? WEIGHTS.family : familyTheme ? WEIGHTS.family * 0.6 : themes.has('th:craft') ? WEIGHTS.family * 0.25 : 0;
    if (p > 0) {
      score += p;
      if (bandMatch) reasons.push({ text: 'お子さまの年齢に合いそう', points: p });
      else if (familyTheme) reasons.push({ text: '親子で楽しめそう', points: p });
    }
  }

  // お住まいの市町。イベントの場所・タイトルから判定する。
  if (profile.municipality) {
    const eventMunicipality = municipalityFromText(`${e.title} ${e.locationName ?? ''}`) ?? e.municipality ?? null;
    if (eventMunicipality === profile.municipality) {
      score += WEIGHTS.locality;
      reasons.push({ text: 'お住まいの市町のイベント', points: WEIGHTS.locality });
    }
  }

  // 年代の傾向(弱い目安)。理由としては見せない。
  if (profile.ageBand) {
    const prior = AGE_PRIOR_THEMES[profile.ageBand] ?? [];
    if (prior.some((t) => themes.has(`th:${t}`))) score += WEIGHTS.agePrior;
  }

  // 過去の参加の傾向: そのイベントのテーマのうち、履歴に最も多く現れるものの割合 × 信頼度。
  if (affinity.share.size > 0) {
    let best = 0;
    for (const t of themes) best = Math.max(best, affinity.share.get(t) ?? 0);
    const p = WEIGHTS.history * best * affinity.confidence;
    if (p > 0) {
      score += p;
      if (best >= 0.4) reasons.push({ text: '過去に参加したジャンルに近い', points: p });
    }
  }

  return {
    score,
    reasons: reasons.sort((a, b) => b.points - a.points).slice(0, 2).map((r) => r.text),
  };
}
