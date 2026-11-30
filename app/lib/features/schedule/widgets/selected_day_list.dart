import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../common/format/date_format.dart';
import '../../common/widgets/async_value_view.dart';
import '../schedule_providers.dart';
import 'reservation_tile.dart';

/// 選択日の予約リスト。予約が無い日は空表示。タップでイベント詳細へ(via=schedule)。
class SelectedDayList extends ConsumerWidget {
  const SelectedDayList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    // dayKey は UTC。ローカルの同じ年月日として表示する。
    final heading = formatDateJa(DateTime(day.year, day.month, day.day));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            '$headingの予約',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        AsyncValueView(
          value: ref.watch(reservationsByDayProvider),
          onRetry: () => ref.invalidate(reservationsProvider),
          isEmpty: (_) => false,
          data: (byDay) {
            final reservations = byDay[day] ?? const [];
            if (reservations.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('この日の予約はありません')),
              );
            }
            return Column(
              children: [
                for (final r in reservations)
                  ReservationTile(
                    reservation: r,
                    onTap: () => AppRouter.openEventDetail(
                      context,
                      eventId: r.eventId,
                      via: AnalyticsVia.schedule,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
