import { isRealDate } from '../core/dates.js';
import { normalizePhone } from '../core/phone.js';
import type { Completeness } from '../core/types.js';
import { saysCancelled } from './cancelWords.js';

// backend_spec 8.5.7 ④ サーバー側の二重検証。AIが isEvent=true と言っても鵜呑みにしない。
// すべて純粋関数(ネットワーク・時刻・乱数に依存しない。今日の日付は引数で受ける)。

export const CONFIDENCE_THRESHOLD = 0.6;
export const MAX_DESCRIPTION_CHARS = 120;

/** AI(または iCal 解析)が返す1件。形が崩れていても受けられるよう、検証関数は unknown を受ける。 */
export interface ExtractedCandidate {
  isEvent: boolean;
  eventType: string;
  title: string;
  startDate: string;
  endDate: string;
  locationName?: string;
  description?: string;
  confidence: number;
  sourceDetailUrl?: string;
  contactPhone?: string;
  cancelled?: boolean;
}

export interface ValidEvent {
  title: string;
  startDate: string;
  endDate: string;
  locationName: string | null;
  description: string | null;
  category: string;
  sourceDetailUrl: string | null;
  /** 問い合わせ先の電話番号(形を整えたもの)。本文に書かれているかは collect.ts で確かめる。 */
  contactPhone: string | null;
  /** 中止・延期の告知(AI の cancelled か、名前に「中止」「延期」)。保存せず、既存のイベントを隠すのに使う。 */
  cancelled: boolean;
  completeness: Completeness;
  missingFields: string[];
}

export type RejectReason =
  | 'not_event'
  | 'missing_title'
  | 'invalid_start_date'
  | 'invalid_end_date'
  | 'past'
  | 'recurring_term'
  | 'admin_service'
  | 'not_for_locals'
  | 'low_confidence';

export type ValidationResult = { ok: true; event: ValidEvent } | { ok: false; reason: RejectReason; title: string };

// 定例・案内を示す語。タイトルに1つでもあれば除外する。
// 「時間」「受付」は通常のイベント説明にも出る語なので、説明文の判定には使わない。
const TITLE_RECURRING_TERMS = ['時間', '受付', '窓口', '毎週', '毎日', '毎月', '随時', '平日', '営業', '開館', '開庁', '定休', '休館'];
// 説明文では、定例だけを示す語が2種類以上あるときに除外する。
const DESCRIPTION_RECURRING_TERMS = ['窓口', '毎週', '毎日', '随時', '平日', '営業', '開館', '開庁', '定休', '休館'];

// 親子のお出かけ・交流ではなく、医療・行政手続き・議会・採用・企業向けにあたるものの語。タイトルに含まれていれば除外する。
// (子育てサロン・親子教室・遊び場などの交流・体験は残す。方針はプロジェクトオーナーと合意済み 2026-11-10)
// 「個別相談」は 2026-12-03 に「思春期の個別相談」(予約制の相談)が通ったため追加。
const TITLE_ADMIN_SERVICE_TERMS = ['健診', '検診', '健康診査', '予防接種', 'ワクチン接種', '個別相談', '納税', '納付', '確定申告', '証明書の交付', '各種手続', '委員会日程', '審議会', '入札', '公募', '企業向け', '事業者向け', '採用試験', '職員採用',
  // 2026-12-17 追加: 就職・採用の催し(アイテムえひめ「インターンシップ&キャリア発見フェア」、四国中央市「合同就職面接会」など)
  'インターンシップ', '就職', '面接会', '企業説明会', '合同説明会'];

// 地域の親子向けのアプリなので、外国籍の方・留学生向けの催しは載せない(プロジェクトオーナーの判断 2026-12-17。
// 実例: 西予市「日本語教室ことばクラス」)。多文化交流のお祭りのように、地域の人が誰でも参加できるものは残す。
const TITLE_NOT_FOR_LOCALS_TERMS = [
  '日本語教室', '日本語講座', '日本語クラス', '日本語学習', '日本語サロン', 'ことばクラス',
  '外国人向け', '外国人の方', '外国人住民', '在住外国人', '外国籍', '外国人留学生', '留学生向け',
  'japanese class', 'japanese language', 'for foreign',
];

const KNOWN_CATEGORIES = ['festival', 'exhibition', 'experience', 'market', 'performance', 'workshop', 'other'];

function str(v: unknown): string {
  return typeof v === 'string' ? v.trim() : '';
}

function num(v: unknown): number {
  if (typeof v === 'number') return v;
  if (typeof v === 'string' && v.trim() !== '') return Number(v);
  return Number.NaN;
}

export function hasRecurringTitle(title: string): boolean {
  return TITLE_RECURRING_TERMS.some((t) => title.includes(t));
}

export function hasAdminServiceTitle(title: string): boolean {
  return TITLE_ADMIN_SERVICE_TERMS.some((t) => title.includes(t));
}

export function hasNotForLocalsTitle(title: string): boolean {
  const t = title.normalize('NFKC').toLowerCase();
  return TITLE_NOT_FOR_LOCALS_TERMS.some((w) => t.includes(w));
}

/** 今の規則で、題名だけで載せないと分かるか(行政サービス・外国籍の方向け)。規則を足したとき、載っているものを隠すのにも使う。 */
export function excludedByTitle(title: string): 'admin_service' | 'not_for_locals' | null {
  if (hasAdminServiceTitle(title)) return 'admin_service';
  if (hasNotForLocalsTitle(title)) return 'not_for_locals';
  return null;
}

export function hasRecurringDescription(description: string): boolean {
  return DESCRIPTION_RECURRING_TERMS.filter((t) => description.includes(t)).length >= 2;
}

/** 1件を検証する。today は JST の YYYY-MM-DD。 */
export function validateExtracted(raw: unknown, today: string): ValidationResult {
  const o = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
  const title = str(o.title);
  const reject = (reason: RejectReason): ValidationResult => ({ ok: false, reason, title });

  if (o.isEvent !== true || o.eventType === 'not_an_event') return reject('not_event');
  if (title === '') return reject('missing_title');

  const startDate = str(o.startDate);
  if (!isRealDate(startDate)) return reject('invalid_start_date');
  const endDate = str(o.endDate) || startDate;
  if (!isRealDate(endDate) || endDate < startDate) return reject('invalid_end_date');
  if (endDate < today) return reject('past');

  const excluded = excludedByTitle(title);
  if (excluded) return reject(excluded);

  const description = str(o.description).slice(0, MAX_DESCRIPTION_CHARS);
  if (hasRecurringTitle(title) || hasRecurringDescription(description)) return reject('recurring_term');

  const confidence = num(o.confidence);
  if (!Number.isFinite(confidence) || confidence < CONFIDENCE_THRESHOLD) return reject('low_confidence');

  const locationName = str(o.locationName);
  const missingFields = [
    ...(locationName === '' ? ['locationName'] : []),
    ...(description === '' ? ['description'] : []),
  ];
  const eventType = str(o.eventType);
  return {
    ok: true,
    event: {
      title,
      startDate,
      endDate,
      locationName: locationName || null,
      description: description || null,
      category: KNOWN_CATEGORIES.includes(eventType) ? eventType : 'other',
      sourceDetailUrl: str(o.sourceDetailUrl) || null,
      contactPhone: normalizePhone(str(o.contactPhone)),
      cancelled: o.cancelled === true || saysCancelled(title),
      completeness: missingFields.length === 0 ? 'full' : 'partial',
      missingFields,
    },
  };
}

// 告知ページの見出しに付く語尾。AI がページの見出しをそのまま使うか、催しの名前だけにするかで揺れる
// (実例 2026-12-03: 「『ＪＡえひめ未来 農業まつり２０２６』 の開催について」と「JAえひめ未来 農業まつり2026」)。
const TITLE_NOTICE_SUFFIX = /(を開催します|を開催しました|開催のお知らせ|のお知らせ|の開催について|開催について|について)$/;
// 括弧・引用符。付け方が揺れるので比較では無視する。
const TITLE_QUOTES = /[「」『』【】〔〕〈〉《》"'“”‘’`]/g;

/**
 * 重複判定キー: 名前 + 開始日。名前は全角半角・大小文字・空白・括弧と引用符・告知の語尾(「の開催について」など)を揃え、
 * 丸括弧の中(読みがな・主催者などの補足)は無視する(実例: 「蔡翰平（さい かんぺい）ピアノリサイタル」と「蔡翰平ピアノリサイタル」)。
 * 表示する名前は変えない(比較のときだけ揃える)。
 */
export function dedupeKey(title: string, startDate: string): string {
  return `${titleCore(title)}|${startDate}`;
}

/** 比較用に揃えた名前(dedupeKey と同じ揃え方)。 */
export function titleCore(title: string): string {
  const t = title.normalize('NFKC').toLowerCase().replace(/\s+/g, '');
  const core = t.replace(/\([^()]*\)/g, '').replace(TITLE_QUOTES, '').replace(TITLE_NOTICE_SUFFIX, '').replace(TITLE_NOTICE_TAIL, '');
  return core || t;
}

// 「イルミネーション開催のご案内」と「イルミネーション開催」を揃える(実例 2026-12-16)。
const TITLE_NOTICE_TAIL = /(の)?(開催のご案内|のご案内|開催!?)$/;
/** 名前の一方が他方を含むとみなす最短の長さ(短すぎる語で別の催しをまとめないため)。 */
const MIN_CONTAINED_TITLE = 5;

/**
 * 同じ催しの名前か。揃えた名前が同じか、一方が他方を含む(5文字以上)。
 * 実例 2026-12-16: 「第9回えひめ宇和島みかんフェア」と「あ・ら・伊達な道の駅(宮城県大崎市)『第9回えひめ宇和島みかんフェア』」、
 * 「ピップスおはなし会」と「【図書館】ピップスおはなし会」。
 */
export function sameEventTitle(a: string, b: string): boolean {
  const x = titleCore(a);
  const y = titleCore(b);
  if (x === y) return true;
  const [short, long] = x.length <= y.length ? [x, y] : [y, x];
  return short.length >= MIN_CONTAINED_TITLE && long.includes(short);
}

export interface BatchResult {
  accepted: ValidEvent[];
  rejected: { title: string; reason: RejectReason }[];
}

/** 複数件を検証し、同一回答内の title+startDate 重複は最初の1件に絞る。 */
export function validateAll(raws: unknown[], today: string): BatchResult {
  const accepted: ValidEvent[] = [];
  const rejected: BatchResult['rejected'] = [];
  const seen = new Set<string>();
  for (const raw of raws) {
    const r = validateExtracted(raw, today);
    if (!r.ok) {
      rejected.push({ title: r.title, reason: r.reason });
      continue;
    }
    const key = dedupeKey(r.event.title, r.event.startDate);
    if (seen.has(key)) continue;
    seen.add(key);
    accepted.push(r.event);
  }
  return { accepted, rejected };
}
