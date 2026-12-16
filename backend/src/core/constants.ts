// 複数ハンドラで共有する選択肢・上限値。

export const AGE_BANDS = ['10s', '20s', '30s', '40s', '50s', '60s+'] as const;

export const CHILD_AGE_BANDS = ['0-3', '4-6', '7-12', '13-18'] as const;

/** 愛媛県の20市町(11市9町)。識別子はローマ字スラッグ。 */
export const MUNICIPALITIES = [
  'matsuyama', 'imabari', 'uwajima', 'yawatahama', 'niihama', 'saijo',
  'ozu', 'iyo', 'shikokuchuo', 'seiyo', 'toon',
  'kamijima', 'kumakogen', 'masaki', 'tobe', 'uchiko', 'ikata',
  'matsuno', 'kihoku', 'ainan',
] as const;

/** 市町の識別子 → 表記。イベントの場所の文字列からの判定(personalization.ts)に使う。 */
export const MUNICIPALITY_NAMES: Record<(typeof MUNICIPALITIES)[number], string> = {
  matsuyama: '松山市', imabari: '今治市', uwajima: '宇和島市', yawatahama: '八幡浜市', niihama: '新居浜市', saijo: '西条市',
  ozu: '大洲市', iyo: '伊予市', shikokuchuo: '四国中央市', seiyo: '西予市', toon: '東温市',
  kamijima: '上島町', kumakogen: '久万高原町', masaki: '松前町', tobe: '砥部町', uchiko: '内子町', ikata: '伊方町',
  matsuno: '松野町', kihoku: '鬼北町', ainan: '愛南町',
};

/**
 * イベントカテゴリと興味カテゴリの共通語彙。
 * 収集側は Gemini の eventType をそのまま category に使うため、その enum を含める。
 */
export const CATEGORIES = [
  'festival', 'exhibition', 'experience', 'market', 'performance',
  'workshop', 'nature', 'food', 'sports', 'other',
] as const;

/** measurement_spec_v2.md 2.1 の eventType 一覧。 */
export const LOG_EVENT_TYPES = [
  'app_open', 'screen_view', 'event_impression', 'event_tap', 'event_detail_view',
  'search_performed', 'reservation_created', 'reservation_cancelled',
  'visit_recorded', 'visit_cancelled', 'schedule_opened',
  'submission_started', 'submission_completed', 'business_linked',
  'listing_edited', 'attribute_set', 'locked_page_view', 'alt_app_launch', 'event_shared', 'organizer_contact',
] as const;

export const MAX_LOGS_PER_REQUEST = 50;

export const SOURCE_FETCH_TYPES = ['feed', 'html'] as const;
export const SOURCE_PERMISSION_TYPES = ['public', 'permitted', 'feed'] as const;
/** 収集の優先度。top=毎日 / high=4日に1回 / standard=週1回 / low=2週に1回(sourcePriority.ts)。 */
export const SOURCE_PRIORITIES = ['top', 'high', 'standard', 'low'] as const;

export const SUBMISSION_STATUSES = ['received', 'approved', 'rejected', 'published'] as const;

export const ADMIN_KEY_HEADER = 'x-admin-key';

/** 引き継ぎコードの有効期間(72時間)。 */
export const BUSINESS_LINK_TTL_HOURS = 72;
/** 引き継ぎコードの入力に失敗できる回数と、その数え方の期間。超えたら期間が過ぎるまで受け付けない。 */
export const BUSINESS_LINK_MAX_FAILURES = 5;
export const BUSINESS_LINK_FAILURE_WINDOW_MINUTES = 60;
/** 事業者のメンバーがこの日数アプリを使わなければ、権限を外す(business_listing_spec_v2.md 4.5)。 */
export const BUSINESS_INACTIVE_DAYS = 365;
