import '../domain/models/event.dart';

/// 地理座標のシンプルなモデル（ポリゴン判定用）
class GeoPoint {
  final double latitude;
  final double longitude;

  const GeoPoint({required this.latitude, required this.longitude});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeoPoint &&
          runtimeType == other.runtimeType &&
          latitude == other.latitude &&
          longitude == other.longitude;

  @override
  int get hashCode => latitude.hashCode ^ longitude.hashCode;

  @override
  String toString() => 'GeoPoint(lat: $latitude, lng: $longitude)';
}

/// ポリゴン判定ユーティリティクラス
/// 地図検索のコアロジックとして、なぞった点列からポリゴンを生成し、
/// point-in-polygon判定を行う純粋関数群を提供する。
class PolygonUtils {
  /// 点列からポリゴンを閉じる（始点と終点を接続）
  /// 3点未満の場合はそのまま返す（ポリゴンとして不十分なため）
  static List<GeoPoint> closePolygon(List<GeoPoint> points) {
    // 3点未満はポリゴンを構成できないのでそのまま返す
    if (points.length < 3) {
      return List.from(points);
    }

    // 既に閉じている場合（始点と終点が同一）はそのまま返す
    if (points.first == points.last) {
      return List.from(points);
    }

    // 始点を末尾に追加してポリゴンを閉じる
    return [...points, points.first];
  }

  /// Ray Castingアルゴリズムによるpoint-in-polygon判定
  /// 任意の点がポリゴン内にあるかを判定する。
  /// テスト点から水平方向にレイを飛ばし、ポリゴンの辺との交差回数が
  /// 奇数であれば内部、偶数であれば外部と判定する。
  static bool isPointInPolygon(GeoPoint point, List<GeoPoint> polygon) {
    // ポリゴンが3点未満の場合は判定不可（常にfalse）
    if (polygon.length < 3) {
      return false;
    }

    bool inside = false;
    final int n = polygon.length;

    // Ray Casting法: 各辺との交差判定
    for (int i = 0, j = n - 1; i < n; j = i++) {
      final double xi = polygon[i].latitude;
      final double yi = polygon[i].longitude;
      final double xj = polygon[j].latitude;
      final double yj = polygon[j].longitude;

      // テスト点のlongitudeが辺のlongitude範囲内にあるか確認
      final bool intersect = ((yi > point.longitude) != (yj > point.longitude)) &&
          (point.latitude <
              (xj - xi) * (point.longitude - yi) / (yj - yi) + xi);

      if (intersect) {
        inside = !inside;
      }
    }

    return inside;
  }

  /// イベントリストからポリゴン内のイベントを抽出
  /// Event.locationのlatitude/longitudeを使用してフィルタリングする
  static List<Event> filterEventsInPolygon(
    List<Event> events,
    List<GeoPoint> polygon,
  ) {
    return events.where((event) {
      final point = GeoPoint(
        latitude: event.location.latitude,
        longitude: event.location.longitude,
      );
      return isPointInPolygon(point, polygon);
    }).toList();
  }
}
