// 料金帯(イベント参加費。大人・子ども共通の1人あたりの目安)。specs/business_listing_spec_v2.md 2章。

export const PRICE_BANDS = ['free', 'upTo1000', 'upTo3000', 'over3000', 'unknown'] as const;
export type PriceBand = (typeof PRICE_BANDS)[number];
/** 申請で選べる料金帯(unknown は AI 収集のイベント専用)。 */
export const SUBMITTABLE_PRICE_BANDS = ['free', 'upTo1000', 'upTo3000', 'over3000'] as const;

export const PRICE_LABELS: Record<PriceBand, string> = {
  free: '体験無料',
  upTo1000: '〜1,000円',
  upTo3000: '〜3,000円',
  over3000: '3,000円〜',
  unknown: '料金不明',
};

/**
 * おすすめの補助の点(利用者には見せない。理由にも出さない)。最大5点は、興味カテゴリの一致(15点)の3分の1。
 * 料金不明(AI 収集)は中間にして、有利にも不利にもしない。
 */
export const PRICE_POINTS: Record<PriceBand, number> = {
  free: 5,
  upTo1000: 3,
  upTo3000: 1,
  over3000: 0,
  unknown: 2,
};
