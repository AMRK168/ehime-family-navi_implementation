import 'package:flutter/material.dart';

/// クイックフィルタ1個。[category] があればカテゴリで絞り込み(backend `CATEGORIES` の値)、
/// [keyword] があればキーワード検索のことばとして入力欄に入る。どちらか一方を持つ。
@immutable
class QuickFilter {
  const QuickFilter.category(this.label, String this.category) : keyword = null;
  const QuickFilter.keyword(this.label, String this.keyword) : category = null;

  final String label;
  final String? category;
  final String? keyword;
}

/// S-02 のキーワードチップ。祭り/体験/自然/グルメ/マーケット/展示/音楽 は backend のカテゴリ値、
/// 「子ども」はカテゴリに無いのでキーワードとして検索する。
const List<QuickFilter> kQuickFilters = [
  QuickFilter.category('祭り', 'festival'),
  QuickFilter.category('体験', 'experience'),
  QuickFilter.category('自然', 'nature'),
  QuickFilter.category('グルメ', 'food'),
  QuickFilter.keyword('子ども', '子ども'),
  QuickFilter.category('マーケット', 'market'),
  QuickFilter.category('展示', 'exhibition'),
  QuickFilter.category('音楽', 'performance'),
];

/// 横スクロールの1行チップ。選択中のチップをもう一度押すと解除する。
class KeywordChips extends StatelessWidget {
  const KeywordChips({
    super.key,
    required this.selectedCategory,
    required this.selectedKeyword,
    required this.onCategoryChanged,
    required this.onKeywordChanged,
  });

  final String? selectedCategory;
  final String? selectedKeyword;

  /// null は解除。
  final ValueChanged<String?> onCategoryChanged;
  final ValueChanged<String?> onKeywordChanged;

  bool _isSelected(QuickFilter f) => f.category != null
      ? f.category == selectedCategory
      : f.keyword == selectedKeyword;

  void _toggle(QuickFilter f) {
    final selected = _isSelected(f);
    if (f.category != null) {
      onCategoryChanged(selected ? null : f.category);
    } else {
      onKeywordChanged(selected ? null : f.keyword);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final f in kQuickFilters)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(f.label),
                selected: _isSelected(f),
                onSelected: (_) => _toggle(f),
              ),
            ),
        ],
      ),
    );
  }
}
