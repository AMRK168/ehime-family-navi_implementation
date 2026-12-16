import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../models/event.dart';
import '../common/widgets/async_value_view.dart';
import 'event_detail_providers.dart';
import 'widgets/ai_collected_notice.dart';
import 'widgets/event_header.dart';
import 'widgets/event_info_section.dart';
import 'widgets/organizer_call_button.dart';
import 'widgets/reservation_button.dart';
import 'widgets/share_section.dart';
import 'widgets/visit_button.dart';
import 'widgets/visit_caution_note.dart';

/// S-06 イベント詳細。`initialEvent` があれば即表示し、`getById` の結果が来たら差し替える。
class EventDetailScreen extends ConsumerStatefulWidget {
  const EventDetailScreen({
    super.key,
    required this.eventId,
    this.via = 'direct',
    this.initialEvent,
  });

  final String eventId;

  /// 経由(AnalyticsVia の値)。
  final String via;

  /// 一覧から渡される取得済みイベント(あれば先に表示に使える)。
  final Event? initialEvent;

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen> {
  @override
  void initState() {
    super.initState();
    final analytics = ref.read(analyticsProvider);
    analytics.log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.eventDetail,
    });
    analytics.log(AnalyticsEvents.eventDetailView, {
      AnalyticsKeys.eventId: widget.eventId,
      AnalyticsKeys.via: widget.via,
    });
  }

  @override
  Widget build(BuildContext context) {
    final fetched = ref.watch(eventDetailProvider(widget.eventId));
    // 取得済みの最新があればそれを、なければ一覧から渡された値を使う。
    final event = fetched.valueOrNull ?? widget.initialEvent;

    return Scaffold(
      appBar: AppBar(title: const Text('イベント詳細')),
      body: event == null
          ? AsyncValueView<Event>(
              value: fetched,
              onRetry: () =>
                  ref.invalidate(eventDetailProvider(widget.eventId)),
              data: (_) => const SizedBox.shrink(),
            )
          : _Body(event: event, via: widget.via),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.event, required this.via});

  final Event event;
  final String via;

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        EventHeader(event: event),
        gap,
        EventInfoSection(event: event, via: via),
        const SizedBox(height: 8),
        const VisitCautionNote(),
        if (event.isAiCollected) ...[gap, AiCollectedNotice(event: event)],
        gap,
        ReservationButton(event: event, via: via),
        if (OrganizerCallButton.isShownFor(event)) ...[
          const SizedBox(height: 8),
          OrganizerCallButton(event: event, via: via),
        ],
        gap,
        VisitButton(eventId: event.eventId, via: via),
        gap,
        ShareSection(event: event, via: via),
      ],
    );
  }
}
