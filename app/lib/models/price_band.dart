// 料金帯(イベント参加費。大人・子ども共通の1人あたりの目安)。
// business_listing_spec_v2.md 2章 / backend/src/core/price.ts と同じ値。

abstract final class PriceBand {
  static const String free = 'free';
  static const String upTo1000 = 'upTo1000';
  static const String upTo3000 = 'upTo3000';
  static const String over3000 = 'over3000';

  /// 料金不明。AI収集のイベントは常にこれ。申請では選べない。
  static const String unknown = 'unknown';

  /// 申請・変更の申請で選べる料金帯(安い順)。
  static const List<String> submittable = [free, upTo1000, upTo3000, over3000];

  /// 表示名。知らない値は「料金不明」。
  static String labelOf(String band) => switch (band) {
    free => '体験無料',
    upTo1000 => '〜1,000円',
    upTo3000 => '〜3,000円',
    over3000 => '3,000円〜',
    _ => '料金不明',
  };
}
