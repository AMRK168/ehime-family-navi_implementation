import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../models/event.dart';
import 'recommend_card.dart';

/// オススメ新着の横スクロール。
///
/// カードは遅延生成する(画面外のカードの `event_impression` を先に記録しないため)。
/// 遅延生成の横リストは高さを自分で決める必要があるので、フォントサイズと文字の拡大率から
/// 「バッジ + タイトル2行 + 場所1行」が収まる高さを計算する。固定値ではない。
class RecommendCarousel extends StatelessWidget {
  const RecommendCarousel({super.key, required this.events, required this.via});

  final List<Event> events;
  final String via;

  static const double _cardWidth = 240;

  double _height(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    double lineHeight(TextStyle? style, double fallbackSize) {
      final size = style?.fontSize ?? fallbackSize;
      return scaler.scale(size) * (style?.height ?? 1.5);
    }

    final title = lineHeight(textTheme.titleMedium, 16) * 2;
    final location = math.max(16.0, lineHeight(textTheme.bodySmall, 12));
    const chrome =
        RecommendCard.padding * 2 +
        RecommendCard.badgeSize +
        RecommendCard.gap * 2 +
        4; // 枠線ぶんの余裕
    return chrome + title + location;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height(context),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: events.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) => SizedBox(
          width: _cardWidth,
          child: RecommendCard(event: events[index], via: via),
        ),
      ),
    );
  }
}
