/// スタッフコードの種類
enum StaffRole { stakeholder, organizer }

/// イベント関係者/主催者コード
/// イベントごとに異なるコードを持つ。
class StaffCode {
  final String code;
  final String eventId;
  final String eventTitle;
  final StaffRole role;

  const StaffCode({
    required this.code,
    required this.eventId,
    required this.eventTitle,
    required this.role,
  });
}

/// テスト用コードデータベース
/// 実運用ではサーバーサイドで管理する。
/// 各イベントごとに主催者コード＋関係者コードを設定。
class StaffCodeRegistry {
  static const List<StaffCode> _codes = [
    // evt_001: 新宮あじさい祭り
    StaffCode(code: 'AJISAI2026', eventId: 'evt_001', eventTitle: '新宮あじさい祭り', role: StaffRole.organizer),
    StaffCode(code: 'AJISAI2026-S', eventId: 'evt_001', eventTitle: '新宮あじさい祭り', role: StaffRole.stakeholder),
    // evt_002: 平家谷そうめん流し
    StaffCode(code: 'HEIKE2026', eventId: 'evt_002', eventTitle: '平家谷そうめん流し', role: StaffRole.organizer),
    StaffCode(code: 'HEIKE2026-S', eventId: 'evt_002', eventTitle: '平家谷そうめん流し', role: StaffRole.stakeholder),
    // evt_003: とべ動物園「夜の動物園」
    StaffCode(code: 'TOBE2026', eventId: 'evt_003', eventTitle: 'とべ動物園「夜の動物園」', role: StaffRole.organizer),
    StaffCode(code: 'TOBE2026-S', eventId: 'evt_003', eventTitle: 'とべ動物園「夜の動物園」', role: StaffRole.stakeholder),
    // evt_004: 松山港まつり三津浜花火大会
    StaffCode(code: 'MITSUHAMA2026', eventId: 'evt_004', eventTitle: '松山港まつり三津浜花火大会', role: StaffRole.organizer),
    StaffCode(code: 'MITSUHAMA2026-S', eventId: 'evt_004', eventTitle: '松山港まつり三津浜花火大会', role: StaffRole.stakeholder),
    // evt_005: 金曜ロードショーとジブリ展
    StaffCode(code: 'KINRO-GHIBLI2026', eventId: 'evt_005', eventTitle: '金曜ロードショーとジブリ展', role: StaffRole.organizer),
    StaffCode(code: 'KINRO-GHIBLI2026-S', eventId: 'evt_005', eventTitle: '金曜ロードショーとジブリ展', role: StaffRole.stakeholder),
    // evt_006: みなと祭（おどり大会・花火大会）
    StaffCode(code: 'MINATO2026', eventId: 'evt_006', eventTitle: 'みなと祭（おどり大会・花火大会）', role: StaffRole.organizer),
    StaffCode(code: 'MINATO2026-S', eventId: 'evt_006', eventTitle: 'みなと祭（おどり大会・花火大会）', role: StaffRole.stakeholder),
    // evt_007: 大洲のうかい
    StaffCode(code: 'UKAI2026', eventId: 'evt_007', eventTitle: '大洲のうかい', role: StaffRole.organizer),
    StaffCode(code: 'UKAI2026-S', eventId: 'evt_007', eventTitle: '大洲のうかい', role: StaffRole.stakeholder),
    // evt_008: 第61回松山野球拳おどり
    StaffCode(code: 'YAKYU2026', eventId: 'evt_008', eventTitle: '第61回松山野球拳おどり', role: StaffRole.organizer),
    StaffCode(code: 'YAKYU2026-S', eventId: 'evt_008', eventTitle: '第61回松山野球拳おどり', role: StaffRole.stakeholder),
    // evt_009: 第69回にいはま納涼花火大会
    StaffCode(code: 'NIIHAMA2026', eventId: 'evt_009', eventTitle: '第69回にいはま納涼花火大会', role: StaffRole.organizer),
    StaffCode(code: 'NIIHAMA2026-S', eventId: 'evt_009', eventTitle: '第69回にいはま納涼花火大会', role: StaffRole.stakeholder),
    // evt_010: 第19回書道パフォーマンス甲子園
    StaffCode(code: 'SHODO2026', eventId: 'evt_010', eventTitle: '第19回書道パフォーマンス甲子園', role: StaffRole.organizer),
    StaffCode(code: 'SHODO2026-S', eventId: 'evt_010', eventTitle: '第19回書道パフォーマンス甲子園', role: StaffRole.stakeholder),
    // evt_011: 風早海まつり（納涼花火大会）
    StaffCode(code: 'KAZAHAYA2026', eventId: 'evt_011', eventTitle: '風早海まつり（納涼花火大会）', role: StaffRole.organizer),
    StaffCode(code: 'KAZAHAYA2026-S', eventId: 'evt_011', eventTitle: '風早海まつり（納涼花火大会）', role: StaffRole.stakeholder),
    // evt_012: はたらく乗り物ワンダーランド
    StaffCode(code: 'NORIMONO2026', eventId: 'evt_012', eventTitle: 'はたらく乗り物ワンダーランド', role: StaffRole.organizer),
    StaffCode(code: 'NORIMONO2026-S', eventId: 'evt_012', eventTitle: 'はたらく乗り物ワンダーランド', role: StaffRole.stakeholder),
    // evt_013: 和霊大祭うわじま牛鬼まつり
    StaffCode(code: 'USHIONI2026', eventId: 'evt_013', eventTitle: '和霊大祭うわじま牛鬼まつり', role: StaffRole.organizer),
    StaffCode(code: 'USHIONI2026-S', eventId: 'evt_013', eventTitle: '和霊大祭うわじま牛鬼まつり', role: StaffRole.stakeholder),
    // evt_014: せとうちみなとマルシェ
    StaffCode(code: 'MARCHE2026', eventId: 'evt_014', eventTitle: 'せとうちみなとマルシェ', role: StaffRole.organizer),
    StaffCode(code: 'MARCHE2026-S', eventId: 'evt_014', eventTitle: 'せとうちみなとマルシェ', role: StaffRole.stakeholder),
    // evt_015: 南楽園全国風りんまつりと夏のおもてなし
    StaffCode(code: 'FURIN2026', eventId: 'evt_015', eventTitle: '南楽園全国風りんまつりと夏のおもてなし', role: StaffRole.organizer),
    StaffCode(code: 'FURIN2026-S', eventId: 'evt_015', eventTitle: '南楽園全国風りんまつりと夏のおもてなし', role: StaffRole.stakeholder),
    // evt_016: ガチャガチャ展
    StaffCode(code: 'GACHA2026', eventId: 'evt_016', eventTitle: 'ガチャガチャ展', role: StaffRole.organizer),
    StaffCode(code: 'GACHA2026-S', eventId: 'evt_016', eventTitle: 'ガチャガチャ展', role: StaffRole.stakeholder),
  ];

  /// コードを検証して結果を返す
  static StaffCode? validate(String code) {
    try {
      return _codes.firstWhere((c) => c.code == code);
    } catch (_) {
      return null;
    }
  }
}
