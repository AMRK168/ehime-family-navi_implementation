import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/storage/prefs_providers.dart';
import '../../models/user_attribute.dart';
import '../../repositories/repository_providers.dart';
import 'attribute_draft.dart';

/// アプリのバージョン表示(`1.0.0+1` の形)。
final appVersionProvider = FutureProvider.autoDispose<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return '${info.version}+${info.buildNumber}';
});

/// 端末に保持している利用者属性(再表示用)。未保存・壊れている場合は null。
/// データリセットで消えた値を古いまま返さないよう、画面を閉じたら破棄する。
final savedUserAttributeProvider = Provider.autoDispose<UserAttribute?>((ref) {
  final json = ref.read(localPrefsProvider).userAttributeJson;
  if (json == null) return null;
  try {
    return UserAttribute.fromJson(jsonDecode(json) as Map<String, dynamic>);
  } on Object {
    return null;
  }
});

/// S-15 の入力途中の値と保存処理。
class AttributeDraftNotifier extends AutoDisposeNotifier<AttributeDraft> {
  @override
  AttributeDraft build() =>
      AttributeDraft.fromAttribute(ref.read(savedUserAttributeProvider));

  void setAdults(int? value) => state = state.copyWith(adults: () => value);

  void setChildren(int? value) => state = state.copyWith(children: () => value);

  void setAgeBand(String? value) =>
      state = state.copyWith(ageBand: () => value);

  void setMunicipality(String? value) =>
      state = state.copyWith(municipality: () => value);

  void toggleChildAgeBand(String value) =>
      state = state.copyWith(childAgeBands: _toggled(state.childAgeBands, value));

  void toggleInterest(String value) =>
      state = state.copyWith(interests: _toggled(state.interests, value));

  Set<String> _toggled(Set<String> current, String value) {
    final next = {...current};
    if (!next.remove(value)) next.add(value);
    return next;
  }

  /// サーバーと端末に保存し、`attribute_set` を記録する。失敗時は ApiException。
  Future<void> save() async {
    final attribute = state.toAttribute();
    await ref.read(attributeRepositoryProvider).save(attribute);
    await ref
        .read(localPrefsProvider)
        .setUserAttributeJson(jsonEncode(attribute.toJson()));
    final shape = state.familyShape;
    ref.read(analyticsProvider).log(AnalyticsEvents.attributeSet, {
      AnalyticsKeys.ageBand: ?attribute.ageBand,
      AnalyticsKeys.municipality: ?attribute.municipality,
      AnalyticsKeys.familyShape: ?shape,
      AnalyticsKeys.interestCount: attribute.interestCategories.length,
    });
  }
}

final attributeDraftProvider =
    NotifierProvider.autoDispose<AttributeDraftNotifier, AttributeDraft>(
      AttributeDraftNotifier.new,
    );
