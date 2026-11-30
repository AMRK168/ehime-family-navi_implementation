import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'analytics_events.dart';
import 'analytics_service.dart';

/// イベントカードの表示を `event_impression` として1回だけ記録するラッパ。
///
/// - 同じ State(=同じ画面表示中の同じカード)では何度 rebuild しても1回。
/// - タブ切替などで非表示(TickerMode 無効)の間は記録せず、表示された時点で記録する。
/// - リストの再生成(スクロールで破棄→再表示)は別回として扱う(measurement_spec 8章 未確定3の既定)。
///
/// `EventCard` が内蔵しているので、通常は直接使わない。独自カードを作る場合のみ使う。
class ImpressionDetector extends ConsumerStatefulWidget {
  const ImpressionDetector({
    super.key,
    required this.eventId,
    required this.via,
    required this.child,
  });

  final String eventId;

  /// 経由(`AnalyticsVia` の値)。
  final String via;
  final Widget child;

  @override
  ConsumerState<ImpressionDetector> createState() => _ImpressionDetectorState();
}

class _ImpressionDetectorState extends ConsumerState<ImpressionDetector> {
  bool _logged = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _logIfVisible();
  }

  @override
  void didUpdateWidget(ImpressionDetector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.eventId != widget.eventId || oldWidget.via != widget.via) {
      _logged = false;
      _logIfVisible();
    }
  }

  void _logIfVisible() {
    if (_logged || !TickerMode.valuesOf(context).enabled) return;
    _logged = true;
    ref.read(analyticsProvider).log(AnalyticsEvents.eventImpression, {
      AnalyticsKeys.eventId: widget.eventId,
      AnalyticsKeys.via: widget.via,
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
