import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/analytics_service.dart';
import '../../../core/analytics/impression_tracker.dart';
import '../../../models/event.dart';
import '../../common/format/date_format.dart';
import '../../common/widgets/ai_collected_badge.dart';
import '../../common/widgets/closed_today_label.dart';
import '../../common/widgets/date_badge.dart';

/// オススメ新着の横スクロール用カード(丸い日付バッジ + タイトル + 場所)。
///
/// `EventCard` は全幅の一覧用なので、横スクロール向けに別レイアウトにしている。
/// 表示ログ(`event_impression`)とタップログ(`event_tap`)は `EventCard` と同じ内容を記録する。
class RecommendCard extends ConsumerWidget {
  const RecommendCard({super.key, required this.event, required this.via});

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
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, ref),
          child: Padding(
            padding: const EdgeInsets.all(RecommendCard.padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DateBadge(
                      date: event.startDate,
                      endDate: event.endDate,
                      size: RecommendCard.badgeSize,
                    ),
                    const Spacer(),
                    ClosedTodayLabel(event: event),
                    if (event.isAiCollected) ...[
                      const SizedBox(width: 4),
                      const AiCollectedBadge(),
                    ],
                  ],
                ),
                const SizedBox(height: RecommendCard.gap),
                // 残りの高さに収まる行数だけ表示する(あふれさせない)。
                Expanded(
                  child: Text(
                    event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: RecommendCard.gap),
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// カード内側の余白。高さ計算(`RecommendCarousel`)と共有する。
  static const double padding = 14;

  /// 要素間の隙間。
  static const double gap = 8;

  /// 日付バッジの直径。
  static const double badgeSize = 44;
}
