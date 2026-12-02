import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/map/ehime_map_data.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../bulletin/event_detail_screen.dart';

/// なぞって探す画面
/// 愛媛県20市町の境界データを含む本格的な地図上で、
/// 指でなぞった範囲（パス）内のイベントを表示する。
/// 地図座標データは lib/data/map/ehime_map_data.dart から読み込む。
class MapSearchScreen extends ConsumerStatefulWidget {
  const MapSearchScreen({super.key});

  @override
  ConsumerState<MapSearchScreen> createState() => _MapSearchScreenState();
}

class _MapSearchScreenState extends ConsumerState<MapSearchScreen> {
  final List<Offset> _drawPath = [];
  bool _isDrawing = false;
  List<Event> _filteredEvents = [];
  Size _canvasSize = Size.zero;

  // 愛媛県の座標範囲（EhimeMapBoundsから取得）
  static const double _minLat = EhimeMapBounds.minLat;
  static const double _maxLat = EhimeMapBounds.maxLat;
  static const double _minLon = EhimeMapBounds.minLon;
  static const double _maxLon = EhimeMapBounds.maxLon;

  /// 地図データが存在するかどうかを判定
  bool get _hasMapData =>
      ehimeOutlineLatLng.isNotEmpty ||
      ehimeMunicipalities.isNotEmpty ||
      regionBorderLines.isNotEmpty;

  /// 緯度経度をキャンバス座標に変換
  Offset _geoToCanvas(double lat, double lon) {
    final x = (lon - _minLon) / (_maxLon - _minLon) * _canvasSize.width;
    final y = (_maxLat - lat) / (_maxLat - _minLat) * _canvasSize.height;
    return Offset(x, y);
  }

  /// キャンバス座標が描画パス内に含まれるか判定（レイキャスティング法）
  bool _isPointInPath(Offset point) {
    if (_drawPath.length < 3) return false;

    // レイキャスティング法で多角形内判定
    int crossings = 0;
    for (int i = 0; i < _drawPath.length; i++) {
      final a = _drawPath[i];
      final b = _drawPath[(i + 1) % _drawPath.length];

      if ((a.dy <= point.dy && b.dy > point.dy) ||
          (b.dy <= point.dy && a.dy > point.dy)) {
        final t = (point.dy - a.dy) / (b.dy - a.dy);
        if (point.dx < a.dx + t * (b.dx - a.dx)) {
          crossings++;
        }
      }
    }
    return crossings.isOdd;
  }

  /// なぞった範囲内のイベントを抽出する
  void _filterEventsInPath(List<Event> events) {
    if (_drawPath.length < 3 || _canvasSize == Size.zero) {
      _filteredEvents = [];
      return;
    }

    _filteredEvents = events.where((event) {
      final pos =
          _geoToCanvas(event.location.latitude, event.location.longitude);
      return _isPointInPath(pos);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    // カテゴリフィルタなしの全イベントを取得
    final eventsAsync = ref.watch(allEventsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('なぞって探す'),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                _drawPath.clear();
                _filteredEvents = [];
              });
            },
            child: const Text('リセット'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 地図エリア
          Expanded(
            flex: 3,
            child: Container(
              margin: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    _canvasSize =
                        Size(constraints.maxWidth, constraints.maxHeight);
                    return GestureDetector(
                      onPanStart: (details) {
                        setState(() {
                          _isDrawing = true;
                          _drawPath.clear();
                          _drawPath.add(details.localPosition);
                          _filteredEvents = [];
                        });
                      },
                      onPanUpdate: (details) {
                        if (_isDrawing) {
                          setState(() {
                            _drawPath.add(details.localPosition);
                          });
                        }
                      },
                      onPanEnd: (details) {
                        _isDrawing = false;
                        // パスを閉じてフィルタリング
                        eventsAsync.whenData((events) {
                          setState(() {
                            _filterEventsInPath(events);
                          });
                        });
                      },
                      child: CustomPaint(
                        size: _canvasSize,
                        painter: _EhimeMapPainter(
                          events: eventsAsync.valueOrNull ?? [],
                          drawPath: _drawPath,
                          geoToCanvas: _geoToCanvas,
                          canvasSize: _canvasSize,
                        ),
                        child: _drawPath.isEmpty
                            ? Center(
                                child: _hasMapData
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.gesture,
                                              size: 48, color: Colors.grey),
                                          SizedBox(height: 8),
                                          Text(
                                            '指で範囲をなぞってください',
                                            style: TextStyle(
                                                color: Colors.grey,
                                                fontSize: 13),
                                          ),
                                        ],
                                      )
                                    : const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.map_outlined,
                                              size: 48,
                                              color: Colors.orange),
                                          SizedBox(height: 8),
                                          Text(
                                            '地図データが未設定です',
                                            style: TextStyle(
                                                color: Colors.orange,
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold),
                                          ),
                                          SizedBox(height: 4),
                                          Text(
                                            'lib/data/map/ehime_map_data.dart に\n座標データを追加してください',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                                color: Colors.grey,
                                                fontSize: 11),
                                          ),
                                          SizedBox(height: 12),
                                          Text(
                                            'なぞり検索は地図データなしでも動作します',
                                            style: TextStyle(
                                                color: Colors.grey,
                                                fontSize: 10),
                                          ),
                                        ],
                                      ),
                              )
                            : const SizedBox.expand(),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          // 結果エリア
          Expanded(
            flex: 2,
            child: _filteredEvents.isEmpty
                ? Center(
                    child: Text(
                      _drawPath.isEmpty
                          ? '地図上で範囲をなぞると結果が表示されます'
                          : '範囲内にイベントがありません',
                      style:
                          TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: _filteredEvents.length,
                    itemBuilder: (context, index) {
                      final event = _filteredEvents[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.location_on,
                              color: Color(0xFFFF8C00)),
                          title: Text(event.title,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w600)),
                          subtitle: Text(event.category,
                              style: const TextStyle(fontSize: 12)),
                          trailing: const Icon(Icons.chevron_right, size: 18),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    EventDetailScreen(event: event),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 愛媛県地図描画用 CustomPainter
// 地図データは ehime_map_data.dart から取得
// ---------------------------------------------------------------------------

/// 愛媛県地図キャンバス描画（境界線・市町名・イベントドット付き）
class _EhimeMapPainter extends CustomPainter {
  final List<Event> events;
  final List<Offset> drawPath;
  final Offset Function(double lat, double lon) geoToCanvas;
  final Size canvasSize;

  _EhimeMapPainter({
    required this.events,
    required this.drawPath,
    required this.geoToCanvas,
    required this.canvasSize,
  });

  // ─── 主要市町名ラベル（重なり回避のため主要10市町のみ表示） ─────────────────
  static const List<String> _majorCityLabels = [
    '松山市',
    '今治市',
    '新居浜市',
    '西条市',
    '四国中央市',
    '宇和島市',
    '八幡浜市',
    '大洲市',
    '西予市',
    '伊予市',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // 1. 愛媛県輪郭の描画（データがある場合のみ）
    _drawEhimeOutline(canvas);

    // 2. 市町村個別ポリゴンの描画（outlineがある場合のみ）
    _drawMunicipalityPolygons(canvas);

    // 3. 地域境界線の描画（データがある場合のみ）
    _drawRegionBorders(canvas);

    // 4. 市町名ラベルの描画（データがある場合のみ）
    _drawCityLabels(canvas);

    // 5. イベントドットの描画（地図データなしでも動作）
    _drawEventDots(canvas, size);

    // 6. なぞり描画（ユーザーの指パス、地図データなしでも動作）
    _drawUserPath(canvas);
  }

  /// 愛媛県輪郭ポリゴンを描画
  void _drawEhimeOutline(Canvas canvas) {
    // データが空ならスキップ
    if (ehimeOutlineLatLng.isEmpty) return;

    final path = Path();
    final firstPoint =
        geoToCanvas(ehimeOutlineLatLng[0][0], ehimeOutlineLatLng[0][1]);
    path.moveTo(firstPoint.dx, firstPoint.dy);

    for (int i = 1; i < ehimeOutlineLatLng.length; i++) {
      final point =
          geoToCanvas(ehimeOutlineLatLng[i][0], ehimeOutlineLatLng[i][1]);
      path.lineTo(point.dx, point.dy);
    }
    path.close();

    // 薄い緑で塗りつぶし
    final fillPaint = Paint()
      ..color = const Color(0xFF4CAF50).withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // 濃い緑で枠線
    final strokePaint = Paint()
      ..color = const Color(0xFF2E7D32).withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, strokePaint);
  }

  /// 市町村個別ポリゴンを描画（outlineデータがある市町村のみ）
  void _drawMunicipalityPolygons(Canvas canvas) {
    for (final municipality in ehimeMunicipalities) {
      // outlineがnullの場合はスキップ
      if (municipality.outline == null || municipality.outline!.isEmpty) {
        continue;
      }

      final outline = municipality.outline!;
      final path = Path();
      final firstPoint = geoToCanvas(outline[0][0], outline[0][1]);
      path.moveTo(firstPoint.dx, firstPoint.dy);

      for (int i = 1; i < outline.length; i++) {
        final point = geoToCanvas(outline[i][0], outline[i][1]);
        path.lineTo(point.dx, point.dy);
      }
      path.close();

      // 地域ごとに薄い塗りつぶし色を変える
      final Color fillColor;
      switch (municipality.region) {
        case '東予':
          fillColor = const Color(0xFF1565C0).withValues(alpha: 0.06);
        case '中予':
          fillColor = const Color(0xFF2E7D32).withValues(alpha: 0.06);
        case '南予':
          fillColor = const Color(0xFF6A1B9A).withValues(alpha: 0.06);
        default:
          fillColor = Colors.grey.withValues(alpha: 0.06);
      }

      final fillPaint = Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, fillPaint);

      // 境界線を細い灰色で描画
      final strokePaint = Paint()
        ..color = Colors.grey.shade400
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      canvas.drawPath(path, strokePaint);
    }
  }

  /// 地域境界線（東予/中予/南予）を描画
  void _drawRegionBorders(Canvas canvas) {
    // データが空ならスキップ
    if (regionBorderLines.isEmpty) return;

    final borderPaint = Paint()
      ..color = Colors.grey.shade500
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (final borderLine in regionBorderLines) {
      _drawBorderLine(canvas, borderLine, borderPaint);
    }
  }

  /// 境界線1本を点線で描画
  void _drawBorderLine(
      Canvas canvas, List<List<double>> points, Paint paint) {
    if (points.length < 2) return;

    // 点線で描画するため、短い線分を繰り返す
    const double dashLength = 5.0;
    const double gapLength = 3.0;

    for (int i = 0; i < points.length - 1; i++) {
      final start = geoToCanvas(points[i][0], points[i][1]);
      final end = geoToCanvas(points[i + 1][0], points[i + 1][1]);

      // 2点間の距離を計算
      final dx = end.dx - start.dx;
      final dy = end.dy - start.dy;
      final distance =
          (dx * dx + dy * dy) > 0 ? (dx * dx + dy * dy) : 1.0;
      final totalLength = _sqrt(distance);
      final unitX = dx / totalLength;
      final unitY = dy / totalLength;

      double drawn = 0;
      bool isDash = true;
      while (drawn < totalLength) {
        final segmentLength = isDash ? dashLength : gapLength;
        final actualLength =
            (drawn + segmentLength > totalLength)
                ? totalLength - drawn
                : segmentLength;

        if (isDash) {
          final segStart = Offset(
            start.dx + unitX * drawn,
            start.dy + unitY * drawn,
          );
          final segEnd = Offset(
            start.dx + unitX * (drawn + actualLength),
            start.dy + unitY * (drawn + actualLength),
          );
          canvas.drawLine(segStart, segEnd, paint);
        }
        drawn += actualLength;
        isDash = !isDash;
      }
    }
  }

  /// 簡易平方根（dart:mathを使わずに計算）
  static double _sqrt(double value) {
    if (value <= 0) return 0;
    double x = value;
    double y = (x + 1) / 2;
    while (y < x) {
      x = y;
      y = (x + value / x) / 2;
    }
    return x;
  }

  /// 市町名ラベルを描画
  void _drawCityLabels(Canvas canvas) {
    // データが空ならスキップ
    if (ehimeMunicipalities.isEmpty) return;

    for (final municipality in ehimeMunicipalities) {
      // 主要10市町のみラベル表示
      if (!_majorCityLabels.contains(municipality.name)) continue;

      final pos = geoToCanvas(municipality.lat, municipality.lon);

      // 地域ごとに色を変える
      final Color textColor;
      switch (municipality.region) {
        case '東予':
          textColor = const Color(0xFF1565C0); // 青系
        case '中予':
          textColor = const Color(0xFF2E7D32); // 緑系
        case '南予':
          textColor = const Color(0xFF6A1B9A); // 紫系
        default:
          textColor = Colors.black87;
      }

      final textSpan = TextSpan(
        text: municipality.name,
        style: TextStyle(
          color: textColor,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      );
      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();

      // ラベル背景（読みやすさ向上）
      final bgRect = Rect.fromCenter(
        center: pos,
        width: textPainter.width + 6,
        height: textPainter.height + 2,
      );
      final bgPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgRect, const Radius.circular(2)),
        bgPaint,
      );

      // テキスト描画（中心に配置）
      textPainter.paint(
        canvas,
        Offset(
          pos.dx - textPainter.width / 2,
          pos.dy - textPainter.height / 2,
        ),
      );
    }

    // 地域ラベル（東予・中予・南予）を大きめに表示
    _drawRegionLabel(canvas, '東予', 34.00, 133.30, const Color(0xFF1565C0));
    _drawRegionLabel(canvas, '中予', 33.82, 132.78, const Color(0xFF2E7D32));
    _drawRegionLabel(canvas, '南予', 33.30, 132.55, const Color(0xFF6A1B9A));
  }

  /// 地域ラベルを大きめフォントで描画
  void _drawRegionLabel(
      Canvas canvas, String label, double lat, double lon, Color color) {
    final pos = geoToCanvas(lat, lon);
    final textSpan = TextSpan(
      text: label,
      style: TextStyle(
        color: color.withValues(alpha: 0.3),
        fontSize: 16,
        fontWeight: FontWeight.w900,
      ),
    );
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(pos.dx - textPainter.width / 2, pos.dy - textPainter.height / 2),
    );
  }

  /// イベントドット描画（地図データなしでも動作）+ イベント名ラベル
  void _drawEventDots(Canvas canvas, Size size) {
    final pinPaint = Paint()..color = const Color(0xFFFF8C00);
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (final event in events) {
      final pos =
          geoToCanvas(event.location.latitude, event.location.longitude);
      if (pos.dx >= 0 &&
          pos.dx <= size.width &&
          pos.dy >= 0 &&
          pos.dy <= size.height) {
        // オレンジのドット
        canvas.drawCircle(pos, 6, pinPaint);
        // 白い枠線
        canvas.drawCircle(pos, 6, borderPaint);

        // イベント名ラベルをドット横に表示
        final textSpan = TextSpan(
          text: event.title,
          style: const TextStyle(
            color: Color(0xFF333333),
            fontSize: 8,
            fontWeight: FontWeight.w500,
          ),
        );
        final textPainter = TextPainter(
          text: textSpan,
          textDirection: TextDirection.ltr,
          maxLines: 1,
        );
        textPainter.layout(maxWidth: 80);

        // ラベル背景（半透明白）
        final bgRect = Rect.fromLTWH(
          pos.dx + 8,
          pos.dy - textPainter.height / 2 - 1,
          textPainter.width + 4,
          textPainter.height + 2,
        );
        final bgPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.85)
          ..style = PaintingStyle.fill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(bgRect, const Radius.circular(2)),
          bgPaint,
        );

        // テキスト描画
        textPainter.paint(
          canvas,
          Offset(pos.dx + 10, pos.dy - textPainter.height / 2),
        );
      }
    }
  }

  /// なぞり描画（ユーザーの指パス、地図データなしでも動作）
  void _drawUserPath(Canvas canvas) {
    if (drawPath.length <= 1) return;

    final path = Path();
    path.moveTo(drawPath.first.dx, drawPath.first.dy);
    for (int i = 1; i < drawPath.length; i++) {
      path.lineTo(drawPath[i].dx, drawPath[i].dy);
    }
    path.close();

    // オレンジの枠線
    final pathPaint = Paint()
      ..color = const Color(0xFFFF8C00).withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, pathPaint);

    // オレンジの塗りつぶし
    final fillPaint = Paint()
      ..color = const Color(0xFFFF8C00).withValues(alpha: 0.1)
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);
  }

  @override
  bool shouldRepaint(covariant _EhimeMapPainter oldDelegate) => true;
}
