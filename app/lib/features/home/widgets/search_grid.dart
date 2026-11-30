import 'package:flutter/material.dart';

import '../../../app/router.dart';
import '../../search/date_search_screen.dart';
import '../../search/keyword_search_screen.dart';
import '../../search/map_search_screen.dart';
import '../../search/recommend_search_screen.dart';
import 'search_method_card.dart';
import 'search_tones.dart';

/// 2×2の検索方法グリッド(キーワード / 地図 / おすすめ / 日付)。
///
/// 行ごとに `IntrinsicHeight` で高さを内容に合わせ、同じ行のカードは同じ高さにそろえる。
/// 固定高さや `childAspectRatio` を使わないので、文字を拡大してもあふれない。
class SearchGrid extends StatelessWidget {
  const SearchGrid({super.key});

  static const double _gap = 12;

  Widget _row(Widget left, Widget right) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        const SizedBox(width: _gap),
        Expanded(child: right),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          _row(
            SearchMethodCard(
              icon: Icons.search,
              title: 'キーワード',
              description: 'ことばで探す',
              tone: SearchTones.keyword,
              onTap: () => AppRouter.push(context, const KeywordSearchScreen()),
            ),
            SearchMethodCard(
              icon: Icons.map_outlined,
              title: '地図',
              description: 'なぞって探す',
              tone: SearchTones.map,
              onTap: () => AppRouter.push(context, const MapSearchScreen()),
            ),
          ),
          const SizedBox(height: _gap),
          _row(
            SearchMethodCard(
              icon: Icons.auto_awesome,
              title: 'おすすめ',
              description: 'おすすめイベント',
              tone: SearchTones.recommend,
              onTap: () =>
                  AppRouter.push(context, const RecommendSearchScreen()),
            ),
            SearchMethodCard(
              icon: Icons.calendar_month_outlined,
              title: '日付',
              description: '日にちで探す',
              tone: SearchTones.date,
              onTap: () => AppRouter.push(context, const DateSearchScreen()),
            ),
          ),
        ],
      ),
    );
  }
}
