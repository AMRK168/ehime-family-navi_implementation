/// チェックイン・不正検知関連のProvider
library;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/repositories/checkin_service.dart';
import '../../domain/repositories/location_validator.dart';
import '../../services/checkin_guard_service.dart';
import '../../services/point_rule_engine.dart';
import '../../domain/models/point_reward_config.dart';
import '../aws/aws_checkin_service.dart';
import 'aws_service_providers.dart';

/// PointRuleEngineプロバイダー
final pointRuleEngineProvider = Provider<PointRuleEngine>((ref) {
  return const PointRuleEngine(config: PointRewardConfig.defaultConfig);
});

/// 位置検証プロバイダー
final locationValidatorProvider = Provider<LocationValidator?>((ref) {
  return const PassThroughLocationValidator();
});

/// チェックインサービスプロバイダー（AWS直接指定 - フォールバックなし）
/// チェックイン＝ポイント（お金）に直結するため、サーバー障害時はエラー表示する
final checkinServiceProvider = Provider<CheckinService>((ref) {
  return AwsCheckinService(ref.read(apiClientProvider));
});

/// チェックインガードサービスプロバイダー（関係者画面QRスキャン用）
final checkinGuardProvider = Provider<CheckinGuardService>((ref) {
  return CheckinGuardService();
});

/// チェックイン済みイベントIDセット
final checkedInEventIdsProvider = FutureProvider<Set<String>>((ref) async {
  final checkinService = ref.watch(checkinServiceProvider);
  final userId = ref.watch(currentUserIdProvider);
  final history = await checkinService.getCheckinHistory(userId);
  return history.map((record) => record.eventId).toSet();
});

/// 現在のユーザーID（認証モック）
final currentUserIdProvider = StateProvider<String>((ref) => 'user_001');
