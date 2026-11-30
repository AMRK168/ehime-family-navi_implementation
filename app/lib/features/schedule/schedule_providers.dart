import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import '../../models/reservation.dart';
import '../../repositories/repository_providers.dart';

/// 自分の有効な予約の全件。スケジュール(S-07)・予約一覧(S-08)・イベント詳細(S-06)が共有する。
///
/// 予約の作成・取消のあとは `ref.invalidate(reservationsProvider)` で再取得する。
/// これによりカレンダーへ自動反映される(screen_spec S-07)。
final reservationsProvider = FutureProvider<List<Reservation>>((ref) async {
  // ゲストが再発行されたら取り直す。
  ref.watch(currentUserIdProvider);
  return ref.watch(reservationRepositoryProvider).list();
});

/// 日付を `table_calendar` の比較用に年月日だけの UTC 0時へ揃える。
DateTime dayKey(DateTime date) => DateTime.utc(date.year, date.month, date.day);

/// 予約日(年月日)ごとの有効な予約。カレンダーのマーカーと選択日のリストに使う。
final reservationsByDayProvider =
    Provider<AsyncValue<Map<DateTime, List<Reservation>>>>((ref) {
      return ref.watch(reservationsProvider).whenData((list) {
        final byDay = <DateTime, List<Reservation>>{};
        for (final r in list.where((r) => r.isActive)) {
          byDay.putIfAbsent(dayKey(r.reservedDate), () => []).add(r);
        }
        return byDay;
      });
    });

/// スケジュールで選択中の日(年月日のみ。UTC 0時)。
class SelectedDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => dayKey(DateTime.now());

  void select(DateTime day) => state = dayKey(day);
}

final selectedDayProvider = NotifierProvider<SelectedDayNotifier, DateTime>(
  SelectedDayNotifier.new,
);
