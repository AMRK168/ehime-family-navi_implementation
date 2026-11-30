import 'package:ehime_navi_app/features/settings/attribute_draft.dart';
import 'package:ehime_navi_app/models/user_attribute.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('空のドラフトは isEmpty で familyShape も null', () {
    const draft = AttributeDraft();
    expect(draft.isEmpty, isTrue);
    expect(draft.familyShape, isNull);
  });

  test('familyShape は人数構成の型だけを表す', () {
    final draft = const AttributeDraft().copyWith(
      adults: () => 2,
      children: () => 1,
      childAgeBands: {'4-6'},
    );
    expect(draft.familyShape, 'a2c1');
    expect(draft.isEmpty, isFalse);
  });

  test('toAttribute は選択肢の定義順に並べ、子どもがいなければ年齢帯を送らない', () {
    var draft = const AttributeDraft().copyWith(
      adults: () => 2,
      children: () => 2,
      childAgeBands: {'7-12', '0-3'},
      ageBand: () => '30s',
      municipality: () => 'matsuyama',
      interests: {'food', 'nature'},
    );
    var attr = draft.toAttribute();
    expect(attr.familyComposition!.childAgeBands, ['0-3', '7-12']);
    expect(attr.interestCategories, ['nature', 'food']);
    expect(attr.ageBand, '30s');
    expect(attr.municipality, 'matsuyama');

    draft = draft.copyWith(children: () => 0);
    attr = draft.toAttribute();
    expect(attr.familyComposition!.childAgeBands, isEmpty);
  });

  test('保存済みの属性からフォームの初期値を復元できる', () {
    const saved = UserAttribute(
      familyComposition: FamilyComposition(
        adults: 1,
        children: 2,
        childAgeBands: ['0-3'],
      ),
      ageBand: '40s',
      municipality: 'imabari',
      interestCategories: ['sports'],
    );
    final draft = AttributeDraft.fromAttribute(saved);
    expect(draft.adults, 1);
    expect(draft.children, 2);
    expect(draft.childAgeBands, {'0-3'});
    expect(draft.ageBand, '40s');
    expect(draft.municipality, 'imabari');
    expect(draft.interests, {'sports'});
    expect(AttributeDraft.fromAttribute(null).isEmpty, isTrue);
  });
}
