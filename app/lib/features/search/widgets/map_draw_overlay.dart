import 'package:flutter/material.dart';

/// 地図の上に重ねる透明なお絵かき面。パン操作の軌跡を集め、指を離したときに [onCompleted] へ渡す。
/// 座標はこのウィジェット内のローカル座標(論理ピクセル)。地図と同じ領域に重ねて使うこと。
/// 地図自体のドラッグ・ズームは、このオーバーレイが表示されている間は受け付けない。
class MapDrawOverlay extends StatefulWidget {
  const MapDrawOverlay({super.key, required this.onCompleted});

  /// 3点以上の軌跡が描かれたときだけ呼ぶ。
  final ValueChanged<List<Offset>> onCompleted;

  /// 点を間引く最小間隔(論理ピクセル)。
  static const double minStep = 6;

  /// 多角形にするのに最低限必要な点の数。
  static const int minPoints = 3;

  @override
  State<MapDrawOverlay> createState() => _MapDrawOverlayState();
}

class _MapDrawOverlayState extends State<MapDrawOverlay> {
  final List<Offset> _points = [];

  void _add(Offset p) {
    if (_points.isNotEmpty &&
        (p - _points.last).distance < MapDrawOverlay.minStep) {
      return;
    }
    setState(() => _points.add(p));
  }

  void _finish() {
    final stroke = List<Offset>.of(_points);
    setState(_points.clear);
    if (stroke.length >= MapDrawOverlay.minPoints) widget.onCompleted(stroke);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (d) {
        setState(_points.clear);
        _add(d.localPosition);
      },
      onPanUpdate: (d) => _add(d.localPosition),
      onPanEnd: (_) => _finish(),
      onPanCancel: () => setState(_points.clear),
      child: CustomPaint(
        painter: _StrokePainter(
          List<Offset>.of(_points),
          Theme.of(context).colorScheme.primary,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _StrokePainter extends CustomPainter {
  _StrokePainter(this.points, this.color);

  final List<Offset> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_StrokePainter old) =>
      old.points.length != points.length || old.color != color;
}
