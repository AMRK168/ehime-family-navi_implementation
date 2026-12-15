import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/analytics_service.dart';
import '../../../core/analytics/impression_tracker.dart';
import '../../../core/util/open_days.dart';
import '../../../models/event.dart';
import '../format/category_labels.dart';
import '../format/date_format.dart';
import 'ai_collected_badge.dart';
import 'closed_today_label.dart';
import 'date_badge.dart';

/// 一覧用イベントカード。
///
/// - 表示時に `event_impression`(ImpressionDetector 内蔵)を記録。
/// - タップで `event_tap` を記録し、`EventDetailScreen` へ遷移する。
/// - [via] は経由。`AnalyticsVia` の値を渡す(recommend/keyword/map/date/list/home_new)。
class EventCard extends ConsumerWidget {
  const EventCard({super.key, required this.event, required this.via});

  final Event event;
  final String via;

  void _open(BuildContext context, WidgetRef ref) {
    ref.read(analyticsProvider).log(AnalyticsEvents.eventTap, {
      AnalyticsKeys.eventId: event.eventId,
      AnalyticsKeys.via: via,
    });
    AppRouter.openEventDetail(
      context,
      eventId: event.eventId,
      via: via,
      initialEvent: event,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return ImpressionDetector(
      eventId: event.eventId,
      via: via,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, ref),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DateBadge(date: event.startDate, endDate: event.endDate),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.place_outlined,
                            size: 16,
                            color: theme.colorScheme.outline,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              event.locationName ?? kNoValue,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          // Wrap の間隔が空かないよう、出すときだけ並べる。
                          if (isClosedToday(event, DateTime.now()))
                            ClosedTodayLabel(event: event),
                          if (event.category != null)
                            _CategoryChip(label: categoryLabelOf(event.category!)),
                          if (event.isAiCollected) const AiCollectedBadge(),
                        ],
                      ),
                      if (event.recommendReasons.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _ReasonLine(reasons: event.recommendReasons),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// おすすめの理由(/events/recommend の結果にだけ付く)。
class _ReasonLine extends StatelessWidget {
  const _ReasonLine({required this.reasons});

  final List<String> reasons;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.auto_awesome, size: 14, color: theme.colorScheme.primary),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            reasons.join(' / '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
          ),
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: scheme.onPrimaryContainer,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
