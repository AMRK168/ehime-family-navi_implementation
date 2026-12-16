import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../models/reservation.dart';
import '../../repositories/repository_providers.dart';
import '../common/widgets/async_value_view.dart';
import 'schedule_providers.dart';
import 'widgets/cancel_reservation_dialog.dart';
import 'widgets/reservation_tile.dart';

/// S-08 予定の一覧。予定の確認と「予定から外す」。
class ReservationListScreen extends ConsumerStatefulWidget {
  const ReservationListScreen({super.key});

  @override
  ConsumerState<ReservationListScreen> createState() =>
      _ReservationListScreenState();
}

class _ReservationListScreenState extends ConsumerState<ReservationListScreen> {
  final Set<String> _cancelling = {};

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.reservationList,
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(reservationsProvider);
    try {
      await ref.read(reservationsProvider.future);
    } on Object {
      // エラーは一覧側の表示に任せる。
    }
  }

  Future<void> _cancel(Reservation reservation) async {
    if (_cancelling.contains(reservation.reservationId)) return;
    if (!await confirmCancelReservation(context, reservation)) return;
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _cancelling.add(reservation.reservationId));
    try {
      await ref
          .read(reservationRepositoryProvider)
          .cancel(reservation.reservationId);
      ref.invalidate(reservationsProvider);
      ref.read(analyticsProvider).log(AnalyticsEvents.reservationCancelled, {
        AnalyticsKeys.eventId: reservation.eventId,
      });
      messenger.showSnackBar(const SnackBar(content: Text('予定から外しました')));
    } on ApiException catch (e) {
      // すでに無い予約なら一覧も取り直す。
      if (e.code == 'NOT_FOUND') ref.invalidate(reservationsProvider);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _cancelling.remove(reservation.reservationId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('予定の一覧')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: AsyncValueView<List<Reservation>>(
          value: ref.watch(reservationsProvider),
          onRetry: () => ref.invalidate(reservationsProvider),
          emptyMessage: '予定はありません',
          emptyIcon: Icons.event_busy_outlined,
          data: (all) {
            final active = all.where((r) => r.isActive).toList()
              ..sort((a, b) => a.reservedDate.compareTo(b.reservedDate));
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                for (final r in active)
                  ReservationTile(
                    reservation: r,
                    cancelling: _cancelling.contains(r.reservationId),
                    onCancel: () => _cancel(r),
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
      ),
    );
  }
}
