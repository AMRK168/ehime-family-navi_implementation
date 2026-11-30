/// 家族構成(選択式・匿名)。
class FamilyComposition {
  const FamilyComposition({
    required this.adults,
    required this.children,
    this.childAgeBands = const [],
  });

  final int adults;
  final int children;

  /// 例 `0-3` `4-6` `7-12`。
  final List<String> childAgeBands;

  factory FamilyComposition.fromJson(Map<String, dynamic> json) =>
      FamilyComposition(
        adults: (json['adults'] as num?)?.toInt() ?? 0,
        children: (json['children'] as num?)?.toInt() ?? 0,
        childAgeBands: [
          for (final b in (json['childAgeBands'] as List<dynamic>? ?? const []))
            b as String,
        ],
      );

  Map<String, dynamic> toJson() => {
    'adults': adults,
    'children': children,
    'childAgeBands': childAgeBands,
  };
}

/// 利用者属性(`PUT /attributes`。api_contract 2.6)。全項目任意・選択式。
/// 氏名・住所(番地)などの自由記述は持たない。掲載申請の連絡先とは結合しない。
class UserAttribute {
  const UserAttribute({
    this.familyComposition,
    this.ageBand,
    this.municipality,
    this.interestCategories = const [],
  });

  final FamilyComposition? familyComposition;

  /// 例 `10s` `20s` ... `60s_plus`。
  final String? ageBand;

  /// 愛媛県の市町村コード(例 `matsuyama`)。
  final String? municipality;
  final List<String> interestCategories;

  factory UserAttribute.fromJson(Map<String, dynamic> json) => UserAttribute(
    familyComposition: json['familyComposition'] == null
        ? null
        : FamilyComposition.fromJson(
            Map<String, dynamic>.from(json['familyComposition'] as Map),
          ),
    ageBand: json['ageBand'] as String?,
    municipality: json['municipality'] as String?,
    interestCategories: [
      for (final c
          in (json['interestCategories'] as List<dynamic>? ?? const []))
        c as String,
    ],
  );

  Map<String, dynamic> toJson() => {
    if (familyComposition != null)
      'familyComposition': familyComposition!.toJson(),
    if (ageBand != null) 'ageBand': ageBand,
    if (municipality != null) 'municipality': municipality,
    'interestCategories': interestCategories,
  };
}
