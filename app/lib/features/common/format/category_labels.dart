/// イベントカテゴリ(backend `CATEGORIES`)の日本語表示名。
/// 検索のクイックフィルタとイベント詳細の表示で共有する。
const Map<String, String> kCategoryLabels = {
  'festival': '祭り',
  'exhibition': '展示',
  'experience': '体験',
  'market': 'マーケット',
  'performance': '音楽・公演',
  'workshop': 'ワークショップ',
  'nature': '自然',
  'food': 'グルメ',
  'sports': 'スポーツ',
  'other': 'その他',
};

/// カテゴリ値を表示名にする。未知の値はそのまま返す(新カテゴリが来ても落とさない)。
String categoryLabelOf(String category) =>
    kCategoryLabels[category] ?? category;
