/// イベント・検索関連のProvider
library;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/feature_flags.dart';
import '../../domain/models/event.dart';
import '../../domain/repositories/event_provider.dart';
import '../aws/aws_event_provider.dart';
import '../sqlite/sqlite_event_provider.dart';
import 'aws_service_providers.dart';
import 'user_providers.dart';

/// SQLiteイベントプロバイダー
final sqliteEventProvider = Provider<SqliteEventProvider>((ref) {
  return SqliteEventProvider();
});

/// イベントプロバイダー（FeatureFlagsで切り替え）
/// AWS有効 → AwsEventProvider（RDS PostgreSQLから取得）
/// AWS無効 & SQLite有効 → SqliteEventProvider（ローカルキャッシュ）
/// 両方無効 → エラー（イベント情報は最新データが必須）
final eventProviderInstance = Provider<EventProvider>((ref) {
  if (FeatureFlags.enableAwsEventService) {
    return AwsEventProvider(ref.read(apiClientProvider));
  }
  if (FeatureFlags.enableSqlite) {
    return ref.watch(sqliteEventProvider);
  }
  throw UnimplementedError('EventProvider: AWS/SQLiteどちらも無効。イベント取得不可。');
});

/// 選択されたカテゴリ
final selectedCategoryProvider = StateProvider<String?>((ref) => null);

/// イベント一覧取得（掲載期限内のみ表示）
final eventsProvider = FutureProvider<List<Event>>((ref) async {
  final eventService = ref.watch(eventProviderInstance);
  final profile = ref.watch(familyProfileProvider);
  final selectedCategory = ref.watch(selectedCategoryProvider);

  final targetProfile = selectedCategory != null
      ? profile.copyWith(preferredCategories: [selectedCategory])
      : profile;

  final events = await eventService.fetchEvents(profile: targetProfile);
  // 掲載期限内のイベントのみ返す
  return events.where((e) => e.isDisplayable).toList();
});

/// 全イベント取得プロバイダー（カテゴリフィルタなし、掲載期限フィルタあり）
final allEventsProvider = FutureProvider<List<Event>>((ref) async {
  final eventService = ref.watch(eventProviderInstance);
  final profile = ref.watch(familyProfileProvider);
  final events = await eventService.fetchEvents(
    profile: profile.copyWith(preferredCategories: []),
  );
  // 掲載期限内のイベントのみ返す
  return events.where((e) => e.isDisplayable).toList();
});
