import 'package:ehime_navi_app/features/search/polygon_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 緯度 33〜34、経度 132〜133 の正方形(閉じていない)。
  const square = [
    GeoPoint(33, 132),
    GeoPoint(33, 133),
    GeoPoint(34, 133),
    GeoPoint(34, 132),
  ];
  // 凹形(L字): 右上の四角が欠けている。
  const lShape = [
    GeoPoint(0, 0),
    GeoPoint(0, 2),
    GeoPoint(1, 2),
    GeoPoint(1, 1),
    GeoPoint(2, 1),
    GeoPoint(2, 0),
  ];

  group('isPointInPolygon', () {
    test('内側は true、外側は false', () {
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(33.5, 132.5), square),
        isTrue,
      );
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(35, 132.5), square),
        isFalse,
      );
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(33.5, 131), square),
        isFalse,
      );
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(33.5, 134), square),
        isFalse,
      );
    });

    test('閉じた多角形でも同じ結果', () {
      final closed = PolygonUtils.closePolygon(square);
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(33.5, 132.5), closed),
        isTrue,
      );
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(32.9, 132.5), closed),
        isFalse,
      );
    });

    test('凹形のへこみ部分は外側', () {
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(0.5, 1.5), lShape),
        isTrue,
      );
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(1.5, 0.5), lShape),
        isTrue,
      );
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(1.5, 1.5), lShape),
        isFalse,
      );
    });

    test('頂点が3つ未満なら false', () {
      expect(
        PolygonUtils.isPointInPolygon(const GeoPoint(0, 0), const [
          GeoPoint(0, 0),
          GeoPoint(1, 1),
        ]),
        isFalse,
      );
    });
  });

  group('closePolygon', () {
    test('末尾に最初の点を足す', () {
      final closed = PolygonUtils.closePolygon(square);
      expect(closed.length, 5);
      expect(closed.last, closed.first);
    });

    test('すでに閉じていれば足さない・空は空', () {
      final closed = PolygonUtils.closePolygon(square);
      expect(PolygonUtils.closePolygon(closed).length, 5);
      expect(PolygonUtils.closePolygon(const []), isEmpty);
    });
  });

  group('boundingBox', () {
    test('全頂点を含む最小の矩形', () {
      final b = PolygonUtils.boundingBox(lShape)!;
      expect(b.minLat, 0);
      expect(b.maxLat, 2);
      expect(b.minLng, 0);
      expect(b.maxLng, 2);
    });

    test('頂点が無ければ null', () {
      expect(PolygonUtils.boundingBox(const []), isNull);
    });
  });
}
