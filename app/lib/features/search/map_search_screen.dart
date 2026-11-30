import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import 'polygon_utils.dart';
import 'search_providers.dart';
import 'widgets/map_draw_controls.dart';
import 'widgets/map_draw_overlay.dart';
import 'widgets/map_result_panel.dart';
import 'widgets/search_map.dart';

/// S-03 地図検索。「なぞる」で軌跡を集め、地図の緯度経度に変換して多角形にする。
/// 外接矩形でサーバー検索し、多角形内のイベントだけを下の一覧に出す(判定は `PolygonUtils`)。
class MapSearchScreen extends ConsumerStatefulWidget {
  const MapSearchScreen({super.key});

  @override
  ConsumerState<MapSearchScreen> createState() => _MapSearchScreenState();
}

class _MapSearchScreenState extends ConsumerState<MapSearchScreen> {
  GoogleMapController? _controller;
  bool _drawing = false;
  bool _converting = false;

  /// 座標変換の呼び出し回数の上限(軌跡が長いときは間引く)。
  static const int _maxVertices = 120;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.mapSearch,
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  List<Offset> _thin(List<Offset> points) {
    if (points.length <= _maxVertices) return points;
    final step = points.length / _maxVertices;
    return [for (var i = 0; i < _maxVertices; i++) points[(i * step).floor()]];
  }

  /// 画面座標 → 緯度経度。Web の `getLatLng` は地図要素内の論理ピクセル(CSS px)を受け取る。
  Future<void> _onStroke(List<Offset> stroke) async {
    final controller = _controller;
    if (controller == null || _converting) return;
final messenger = ScaffoldMessenger.of(context);
    setState(() => _converting = true);
    try {
      final latLngs = await Future.wait([
        for (final p in _thin(stroke))
          controller.getLatLng(
            ScreenCoordinate(x: p.dx.round(), y: p.dy.round()),
          ),
      ]);
      if (!mounted) return;
      ref.read(mapAreaProvider.notifier).setPolygon([
        for (final l in latLngs) GeoPoint(l.latitude, l.longitude),
      ]);
      setState(() => _drawing = false);
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('範囲を読み取れませんでした。もう一度なぞってください')),
      );
    } finally {
      if (mounted) setState(() => _converting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final polygon = ref.watch(mapAreaProvider);
    // 範囲をなぞるまでは、場所の分かる開催前のイベントすべてのピンを出す。なぞったら範囲内のものだけにする。
    final events =
        ref.watch(mapSearchResultsProvider).valueOrNull?.events ??
        ref.watch(mapOverviewProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('地図で探す')),
      body: Column(
        children: [
          Expanded(
            flex: 5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SearchMap(
                  polygon: polygon,
                  events: events ?? const [],
                  onCreated: (c) => _controller = c,
                ),
                if (_drawing && isMapSupported)
                  PointerInterceptor(child: MapDrawOverlay(onCompleted: _onStroke)),
                Align(
                  alignment: Alignment.topLeft,
                  // Web では地図(HTML要素)の上のボタンがクリックを受け取れないため包む。
                  child: PointerInterceptor(
                    child: MapDrawControls(
                      drawing: _drawing,
                      hasArea: polygon.isNotEmpty,
                      busy: _converting,
                      onToggleDrawing: () => setState(() => _drawing = !_drawing),
                      onClear: ref.read(mapAreaProvider.notifier).clear,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Expanded(flex: 4, child: MapResultPanel()),
        ],
      ),
    );
  }
}
