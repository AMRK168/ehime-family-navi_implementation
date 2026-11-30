import '../../models/user_attribute.dart';
import 'attribute_options.dart';

/// 利用者属性フォームの入力途中の値。画面固有の変換をここに集める。
/// 全項目が任意(null / 空 = 未入力)。
class AttributeDraft {
  const AttributeDraft({
    this.adults,
    this.children,
    this.childAgeBands = const {},
    this.ageBand,
    this.municipality,
    this.interests = const {},
  });

  /// 保存済みの属性からフォームの初期値を作る。
  factory AttributeDraft.fromAttribute(UserAttribute? attribute) {
    if (attribute == null) return const AttributeDraft();
    final family = attribute.familyComposition;
    return AttributeDraft(
      adults: family?.adults,
      children: family?.children,
      childAgeBands: {...?family?.childAgeBands},
      ageBand: attribute.ageBand,
      municipality: attribute.municipality,
      interests: {...attribute.interestCategories},
    );
  }

  final int? adults;
  final int? children;
  final Set<String> childAgeBands;
  final String? ageBand;
  final String? municipality;
  final Set<String> interests;

  bool get _hasFamily => adults != null || children != null;

  bool get isEmpty =>
      !_hasFamily &&
      childAgeBands.isEmpty &&
      ageBand == null &&
      municipality == null &&
      interests.isEmpty;

  /// null 可の項目を null に戻したいので、値は関数で渡す(`adults: () => null`)。
  AttributeDraft copyWith({
    int? Function()? adults,
    int? Function()? children,
    Set<String>? childAgeBands,
    String? Function()? ageBand,
    String? Function()? municipality,
    Set<String>? interests,
  }) => AttributeDraft(
    adults: adults != null ? adults() : this.adults,
    children: children != null ? children() : this.children,
    childAgeBands: childAgeBands ?? this.childAgeBands,
    ageBand: ageBand != null ? ageBand() : this.ageBand,
    municipality: municipality != null ? municipality() : this.municipality,
    interests: interests ?? this.interests,
  );

  /// 人数構成の型(例 `a2c1` = 大人2・子ども1)。家族構成が未入力なら null。
  /// 年齢帯や自由記述は含めない(ログ用)。
  String? get familyShape =>
      _hasFamily ? 'a${adults ?? 0}c${children ?? 0}' : null;

  /// API 送信用に変換する。選択肢の定義順に並べ、子どもがいない場合は年齢帯を送らない。
  UserAttribute toAttribute() {
    final childCount = children ?? 0;
    return UserAttribute(
      familyComposition: _hasFamily
          ? FamilyComposition(
              adults: adults ?? 0,
              children: childCount,
              childAgeBands: childCount > 0
                  ? _inOrder(kChildAgeBandOptions, childAgeBands)
                  : const [],
            )
          : null,
      ageBand: ageBand,
      municipality: municipality,
      interestCategories: _inOrder(kInterestOptions, interests),
    );
  }

  static List<String> _inOrder(
    List<AttributeOption> options,
    Set<String> selected,
  ) => [
    for (final o in options)
      if (selected.contains(o.value)) o.value,
  ];
}
