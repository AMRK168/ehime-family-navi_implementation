/// 永続化・予約済みイベント管理のProvider
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/persistence_service.dart';
import '../sqlite/sqlite_persistence_service.dart';

/// SQLite永続化サービスプロバイダー
final sqlitePersistenceProvider = Provider<SqlitePersistenceService>((ref) {
  return SqlitePersistenceService();
});

/// 永続化サービスプロバイダー
/// main.dart で SharedPreferences インスタンスを注入して override する
final persistenceServiceProvider = Provider<PersistenceService>((ref) {
  throw UnimplementedError('main.dartでProviderScope.overridesを使用してください');
});

/// 予約済みイベントIDを管理するStateNotifier
class ReservedEventIdsNotifier extends StateNotifier<Set<String>> {
  final PersistenceService _persistence;

  ReservedEventIdsNotifier(this._persistence)
      : super(_persistence.restoreReservedEventIds());

  /// イベントIDを予約済みに追加する
  void addEventId(String eventId) {
    state = {...state, eventId};
    _persistence.saveReservedEventIds(state);
  }

  /// イベントIDの予約を解除する
  void removeEventId(String eventId) {
    state = state.where((id) => id != eventId).toSet();
    _persistence.saveReservedEventIds(state);
  }

  /// 全予約を初期化する（データリセット用）
  void reset() {
    state = {};
  }
}

/// 予約済みイベントIDセットを管理するProvider
final reservedEventIdsProvider =
    StateNotifierProvider<ReservedEventIdsNotifier, Set<String>>((ref) {
  final persistence = ref.watch(persistenceServiceProvider);
  return ReservedEventIdsNotifier(persistence);
});
