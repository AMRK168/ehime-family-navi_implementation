import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/platform/maps_availability.dart';
import '../../../models/event.dart';
import '../polygon_utils.dart';

/// 地図が使えないときに出す案内文。
const String kMapUnavailableMessage = '地図を表示できません。APIキーの設定を確認してください';

/// 愛媛県の中心付近(松山)。
const LatLng kEhimeCenter = LatLng(33.84, 132.77);

/// 地図を使えるか(Google Maps JavaScript API が読み込まれているか)。
bool get isMapSupported => isMapsApiLoaded;

/// 検索結果用の Google マップ。なぞった範囲(多角形)と結果イベントのマーカーを描く。
///
/// APIが読み込まれていない、または一定時間たっても地図の準備ができない場合は案内文を出す。
/// APIキーが無効でも地図側はエラーを返さず警告付きの地図になることがあり、
/// その場合はこのウィジェットから検出できない。
class SearchMap extends StatefulWidget {
  const SearchMap({
    super.key,
    required this.polygon,
    required this.events,
    required this.onCreated,
  });

  final List<GeoPoint> polygon;
  final List<Event> events;
  final ValueChanged<GoogleMapController> onCreated;

  /// 地図の準備完了を待つ時間。超えたら案内文を重ねる。
  static const Duration readyTimeout = Duration(seconds: 8);

  @override
  State<SearchMap> createState() => _SearchMapState();
}

class _SearchMapState extends State<SearchMap> {
  Timer? _timer;
  bool _ready = false;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    if (isMapSupported) {
      _timer = Timer(SearchMap.readyTimeout, () {
        if (mounted && !_ready) setState(() => _timedOut = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Set<Polygon> _polygons(ColorScheme scheme) {
    if (widget.polygon.length < 3) return const {};
    return {
      Polygon(
        polygonId: const PolygonId('search-area'),
        points: [for (final p in widget.polygon) LatLng(p.lat, p.lng)],
        strokeColor: scheme.primary,
        strokeWidth: 3,
        fillColor: scheme.primary.withValues(alpha: 0.2),
      ),
    };
  }

  Set<Marker> _markers() => {
    for (final e in widget.events)
      if (e.latitude != null && e.longitude != null)
        Marker(
          markerId: MarkerId(e.eventId),
          position: LatLng(e.latitude!, e.longitude!),
          infoWindow: InfoWindow(title: e.title),
        ),
  };

  @override
  Widget build(BuildContext context) {
    if (!isMapSupported) return const _MapNotice();
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: const CameraPosition(
            target: kEhimeCenter,
            zoom: 9,
          ),
          polygons: _polygons(scheme),
          markers: _markers(),
          zoomControlsEnabled: false,
          myLocationButtonEnabled: false,
          mapToolbarEnabled: false,
          onMapCreated: (controller) {
            _ready = true;
            _timer?.cancel();
            if (_timedOut) setState(() => _timedOut = false);
            widget.onCreated(controller);
          },
        ),
        if (_timedOut) const _MapNotice(),
      ],
    );
  }
}

/// 地図が使えないときの案内。
class _MapNotice extends StatelessWidget {
  const _MapNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.map_outlined,
                size: 40,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(
                kMapUnavailableMessage,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
