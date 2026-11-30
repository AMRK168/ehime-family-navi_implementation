import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../core/session/session_providers.dart';
import '../../models/event.dart';
import '../../models/reservation.dart';
import '../../models/visit.dart';
import '../../repositories/repository_providers.dart';
import '../schedule/schedule_providers.dart';

/// 最新のイベント詳細(`GET /events/{id}`)。一覧から渡された `initialEvent` は画面側で先に表示する。
final eventDetailProvider = FutureProvider.autoDispose.family<Event, String>((
  ref,
  eventId,
) {
  ref.watch(currentUserIdProvider);
  return ref.watch(eventRepositoryProvider).getById(eventId);
});

/// このイベントの自分の有効な予約。共有の `reservationsProvider` から絞り込む。
final eventReservationsProvider = Provider.autoDispose
    .family<AsyncValue<List<Reservation>>, String>(
      (ref, eventId) => ref
          .watch(reservationsProvider)
          .whenData(
            (all) => [
              for (final r in all)
                if (r.eventId == eventId && r.isActive) r,
            ],
          ),
    );

/// このイベントの自分の来訪記録(「行ってきた」)。null は未記録。本人のみ・非公開。
class EventVisitNotifier
    extends AutoDisposeFamilyAsyncNotifier<Visit?, String> {
  bool _disposed = false;

  @override
  Future<Visit?> build(String arg) async {
    ref.onDispose(() => _disposed = true);
    ref.watch(currentUserIdProvider);
    final visits = await ref.read(visitRepositoryProvider).list();
    for (final v in visits) {
      if (v.eventId == arg) return v;
    }
    return null;
  }

  /// 記録済みなら取消、未記録なら記録する。失敗時は元の状態に戻して [ApiException] を投げる。
  /// 通信中は何もしない(二重タップ対策)。
  Future<void> toggle({required String via}) async {
    final previous = state;
    if (previous.isLoading) return;
    final current = previous.valueOrNull;
    final repository = ref.read(visitRepositoryProvider);
    state = const AsyncLoading<Visit?>().copyWithPrevious(previous);
    try {
      if (current != null) {
        await repository.remove(current.visitId);
        if (_disposed) return;
        ref.read(analyticsProvider).log(AnalyticsEvents.visitCancelled, {
          AnalyticsKeys.eventId: arg,
        });
        state = const AsyncData(null);
      } else {
        final visit = await repository.create(eventId: arg, via: via);
        if (_disposed) return;
        ref.read(analyticsProvider).log(AnalyticsEvents.visitRecorded, {
          AnalyticsKeys.eventId: arg,
          AnalyticsKeys.via: via,
        });
        state = AsyncData(visit);
      }
    } on ApiException {
      if (!_disposed) state = previous;
      rethrow;
    }
  }
}

final eventVisitProvider = AsyncNotifierProvider.autoDispose
    .family<EventVisitNotifier, Visit?, String>(EventVisitNotifier.new);
