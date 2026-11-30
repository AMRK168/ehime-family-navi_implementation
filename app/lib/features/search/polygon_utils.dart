import 'package:flutter/foundation.dart';

/// 緯度経度の1点。地図SDKの型に依存させないための自前クラス(判定ロジックを単体でテストできる)。
@immutable
class GeoPoint {
  const GeoPoint(this.lat, this.lng);

  final double lat;
  final double lng;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);
}

/// 外接矩形(バウンディングボックス)。
@immutable
class GeoBounds {
  const GeoBounds({
    required this.minLat,
    required this.minLng,
    required this.maxLat,
    required this.maxLng,
  });

  final double minLat;
  final double minLng;
  final double maxLat;
  final double maxLng;
}

/// 地図なぞり検索用の多角形ユーティリティ。
abstract final class PolygonUtils {
  /// 多角形を閉じる。最後の点が最初の点と違えば、最初の点を末尾に足した新しいリストを返す。
  static List<GeoPoint> closePolygon(List<GeoPoint> points) {
    if (points.isEmpty) return const [];
    final closed = List<GeoPoint>.of(points);
    if (closed.first != closed.last) closed.add(closed.first);
    return closed;
  }

  /// 全頂点を含む最小の矩形。頂点が無ければ null。
  static GeoBounds? boundingBox(List<GeoPoint> points) {
    if (points.isEmpty) return null;
    var minLat = points.first.lat;
    var maxLat = minLat;
    var minLng = points.first.lng;
    var maxLng = minLng;
    for (final p in points) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lng < minLng) minLng = p.lng;
      if (p.lng > maxLng) maxLng = p.lng;
    }
    return GeoBounds(
      minLat: minLat,
      minLng: minLng,
      maxLat: maxLat,
      maxLng: maxLng,
    );
  }

  /// Ray Casting 法による内外判定。[point] から経度方向(東)へ半直線を引き、
  /// 辺と交差する回数が奇数なら内側。閉じた多角形・閉じていない多角形のどちらでも使える。
  /// 頂点が3つ未満なら面積が無いので false。辺上の点の扱いは不定(検索用途では問題にならない)。
  static bool isPointInPolygon(GeoPoint point, List<GeoPoint> polygon) {
    if (polygon.length < 3) return false;
    var inside = false;
    for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final a = polygon[i];
      final b = polygon[j];
      final crossesLat = (a.lat > point.lat) != (b.lat > point.lat);
      if (!crossesLat) continue;
      final lngAtLat =
          (b.lng - a.lng) * (point.lat - a.lat) / (b.lat - a.lat) + a.lng;
      if (point.lng < lngAtLat) inside = !inside;
    }
    return inside;
  }
}
