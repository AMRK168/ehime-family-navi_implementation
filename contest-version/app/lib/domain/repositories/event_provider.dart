import '../models/event.dart';
import '../models/family_profile.dart';

/// イベント取得の抽象インターフェース
/// 将来のAPI連携時にモック実装から差し替え可能。
abstract class EventProvider {
  Future<List<Event>> fetchEvents({required FamilyProfile profile});
  Future<EventDetail> getEventDetail(String eventId);

  /// イベント情報を更新する（関係者/主催者画面から使用）
  Future<void> updateEvent(Event updated);

  /// イベント情報と説明を更新する（関係者/主催者画面から使用）
  Future<void> updateEventWithDescription(Event updated, String description);

  /// イベントデータを初期状態にリセットする（データリセット用）
  Future<void> resetEvents();
}
