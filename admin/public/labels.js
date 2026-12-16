// ダッシュボード・利用者の画面で使う表記。backend/src/core/constants.ts の選択肢に合わせる。

/** 市町のスラッグ → 表記(MUNICIPALITY_NAMES と同じ)。 */
export const MUNICIPALITY_NAMES = {
  matsuyama: '松山市', imabari: '今治市', uwajima: '宇和島市', yawatahama: '八幡浜市', niihama: '新居浜市', saijo: '西条市',
  ozu: '大洲市', iyo: '伊予市', shikokuchuo: '四国中央市', seiyo: '西予市', toon: '東温市',
  kamijima: '上島町', kumakogen: '久万高原町', masaki: '松前町', tobe: '砥部町', uchiko: '内子町', ikata: '伊方町',
  matsuno: '松野町', kihoku: '鬼北町', ainan: '愛南町',
};

/** 興味カテゴリ(CATEGORIES)。 */
export const INTEREST_LABELS = {
  festival: '祭り・イベント', exhibition: '展示', experience: '体験', market: 'マーケット', performance: '公演',
  workshop: 'ワークショップ', nature: '自然', food: '食', sports: 'スポーツ', other: 'その他',
};

/** 年代(AGE_BANDS)。並びもこの順。 */
export const AGE_LABELS = { '10s': '10代', '20s': '20代', '30s': '30代', '40s': '40代', '50s': '50代', '60s+': '60代以上' };

/** 子どもの年齢帯(CHILD_AGE_BANDS)。 */
export const CHILD_AGE_LABELS = { '0-3': '0〜3歳', '4-6': '4〜6歳', '7-12': '7〜12歳', '13-18': '13〜18歳' };

export const CHILDREN_LABELS = { with: 'あり', without: 'なし', unknown: '未回答' };

/** ログの経由(via)。 */
export const VIA_LABELS = {
  recommend: 'おすすめ', keyword: 'キーワード', map: '地図', date: '日付', list: '一覧', home_new: '新着', other: 'その他',
};

/** 検索の方法(search_performed の method)。 */
export const SEARCH_METHOD_LABELS = { keyword: 'キーワード', map: '地図', date: '日付', recommend: 'おすすめ', other: 'その他' };

/** 主催者への連絡(organizer_contact の method)。「☎ 確認する」とホームページのボタン。 */
export const CONTACT_METHOD_LABELS = { phone: '電話', website: 'ホームページ', other: 'その他' };

/** 準備中ページ(locked_page_view の page)と、代わりに開くアプリ(alt_app_launch の target)。 */
export const LOCKED_PAGE_LABELS = { group: 'グループ', localens: 'みんなの体験(LocaLens)', other: 'その他' };
export const ALT_APP_LABELS = { line: 'LINE', instagram: 'Instagram', other: 'その他' };

/** イベントの出どころ。 */
export const SOURCE_LABELS = { user_submitted: '掲載', ai_collected: '収集' };

/** 対応表にあれば表記、無ければ元の値。 */
export function labelOf(map, key) {
  return map[key] ?? String(key);
}
