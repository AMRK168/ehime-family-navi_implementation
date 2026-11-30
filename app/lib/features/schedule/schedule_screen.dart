import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/main_navigation_providers.dart';
import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../common/widgets/tab_shown_listener.dart';
import 'schedule_providers.dart';
import 'widgets/calendar_view.dart';
import 'widgets/schedule_header.dart';
import 'widgets/selected_day_list.dart';

/// S-07 スケジュール(タブ画面)。予約済みイベントをカレンダーに表示する。
/// 予約の作成・取消は `reservationsProvider` の invalidate で自動反映される。
class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  /// タブが表示されたとき `schedule_opened` を記録する(予約件数つき)。
  Future<void> _logOpened(WidgetRef ref) async {
    try {
      final reservations = await ref.read(reservationsProvider.future);
      ref.read(analyticsProvider).log(AnalyticsEvents.scheduleOpened, {
        AnalyticsKeys.reservationCount: reservations
            .where((r) => r.isActive)
            .length,
      });
    } on Object {
      // 件数が取れないときは記録しない(件数なしのログは集計を歪める)。
    }
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(reservationsProvider);
    try {
      await ref.read(reservationsProvider.future);
    } on Object {
      // エラーは一覧側の表示に任せる。
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TabShownListener(
      tab: MainTab.schedule,
      onShown: () => _logOpened(ref),
      child: Scaffold(
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => _refresh(ref),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24),
              children: const [
                ScheduleHeader(),
                SizedBox(height: 8),
                CalendarView(),
                SelectedDayList(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
