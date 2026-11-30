// 利用者属性(S-15)の選択肢。値は backend/src/core/constants.ts の許容値と一致させる。

/// 選択肢1つ(API に送る値と表示名)。
class AttributeOption {
  const AttributeOption(this.value, this.label);

  final String value;
  final String label;
}

/// 年代(constants.ts `AGE_BANDS`)。
const List<AttributeOption> kAgeBandOptions = [
  AttributeOption('10s', '10代'),
  AttributeOption('20s', '20代'),
  AttributeOption('30s', '30代'),
  AttributeOption('40s', '40代'),
  AttributeOption('50s', '50代'),
  AttributeOption('60s+', '60代以上'),
];

/// 子どもの年齢帯(constants.ts `CHILD_AGE_BANDS`)。
const List<AttributeOption> kChildAgeBandOptions = [
  AttributeOption('0-3', '0〜3歳'),
  AttributeOption('4-6', '4〜6歳'),
  AttributeOption('7-12', '7〜12歳'),
  AttributeOption('13-18', '13〜18歳'),
];

/// 愛媛県の20市町(constants.ts `MUNICIPALITIES`)。
const List<AttributeOption> kMunicipalityOptions = [
  AttributeOption('matsuyama', '松山市'),
  AttributeOption('imabari', '今治市'),
  AttributeOption('uwajima', '宇和島市'),
  AttributeOption('yawatahama', '八幡浜市'),
  AttributeOption('niihama', '新居浜市'),
  AttributeOption('saijo', '西条市'),
  AttributeOption('ozu', '大洲市'),
  AttributeOption('iyo', '伊予市'),
  AttributeOption('shikokuchuo', '四国中央市'),
  AttributeOption('seiyo', '西予市'),
  AttributeOption('toon', '東温市'),
  AttributeOption('kamijima', '上島町'),
  AttributeOption('kumakogen', '久万高原町'),
  AttributeOption('masaki', '松前町'),
  AttributeOption('tobe', '砥部町'),
  AttributeOption('uchiko', '内子町'),
  AttributeOption('ikata', '伊方町'),
  AttributeOption('matsuno', '松野町'),
  AttributeOption('kihoku', '鬼北町'),
  AttributeOption('ainan', '愛南町'),
];

/// 興味カテゴリ(constants.ts `CATEGORIES`)。
const List<AttributeOption> kInterestOptions = [
  AttributeOption('festival', 'お祭り'),
  AttributeOption('exhibition', '展示'),
  AttributeOption('experience', '体験'),
  AttributeOption('market', 'マーケット'),
  AttributeOption('performance', 'ステージ・公演'),
  AttributeOption('workshop', 'ワークショップ'),
  AttributeOption('nature', '自然'),
  AttributeOption('food', 'グルメ'),
  AttributeOption('sports', 'スポーツ'),
  AttributeOption('other', 'その他'),
];

/// 人数の上限(backend `attributes.ts` の MAX_PEOPLE と同じ)。
const int kMaxPeople = 10;
