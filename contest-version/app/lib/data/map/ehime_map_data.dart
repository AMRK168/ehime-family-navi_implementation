// 愛媛県地図データ
// ================================================
// このファイルに地図の座標データを配置してください。
// 別のAIが生成した地図データをここに入れ替えるだけで
// 「なぞって探す」画面の地図が更新されます。
// ================================================

/// 愛媛県の座標範囲（描画領域のマッピング用）
class EhimeMapBounds {
  /// 南端の緯度
  static const double minLat = 32.9;

  /// 北端の緯度
  static const double maxLat = 34.3;

  /// 西端の経度
  static const double minLon = 132.2;

  /// 東端の経度
  static const double maxLon = 133.7;
}

/// 市町村データ
class MunicipalityData {
  final String name;
  final double lat;
  final double lon;
  final String region; // '東予', '中予', '南予'
  /// 市町村の輪郭ポリゴン（緯度経度のリスト）。null の場合はドットのみ表示
  final List<List<double>>? outline;

  const MunicipalityData({
    required this.name,
    required this.lat,
    required this.lon,
    required this.region,
    this.outline,
  });
}

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// ここから下を別のAIに書かせた地図データに差し替えてください
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

/// 愛媛県全体の輪郭（緯度経度のリスト [lat, lon]）
/// ★ ここを差し替え ★
const List<List<double>> ehimeOutlineLatLng = [
  // TODO: 別のAIが生成した愛媛県輪郭データに置き換える
  // 例: [34.05, 133.60], [34.00, 133.40], ...
];

/// 愛媛県20市町のデータ
/// ★ ここを差し替え ★
const List<MunicipalityData> ehimeMunicipalities = [
  // TODO: 別のAIが生成した市町村データに置き換える
  // 各市町村にoutline（輪郭座標）を含めると境界線が描画される
  //
  // 例:
  // MunicipalityData(
  //   name: '松山市',
  //   lat: 33.84,
  //   lon: 132.77,
  //   region: '中予',
  //   outline: [
  //     [33.90, 132.65],
  //     [33.95, 132.75],
  //     [33.88, 132.90],
  //     [33.78, 132.85],
  //     [33.75, 132.70],
  //   ],
  // ),
];

/// 地域境界線データ（東予/中予/南予の区切り）
/// ★ ここを差し替え ★
/// 各リストは [lat, lon] のポイント列で、線として描画される
const List<List<List<double>>> regionBorderLines = [
  // TODO: 東予と中予の境界
  // [ [34.08, 132.95], [33.85, 132.90], [33.70, 133.00] ],
  // TODO: 中予と南予の境界
  // [ [33.70, 132.60], [33.65, 132.75], [33.55, 132.90] ],
];
