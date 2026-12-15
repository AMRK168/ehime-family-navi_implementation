import 'package:flutter/material.dart';

import '../../../core/util/open_days.dart';
import '../../../models/event.dart';

/// 一覧カードの小さな「本日休み」。今日が開催期間内なのに開催日でないときだけ出す(それ以外は何も描かない)。
class ClosedTodayLabel extends StatelessWidget {
  const ClosedTodayLabel({super.key, required this.event, this.now});

  final Event event;

  /// 「今日」の基準(テスト用)。省略時は現在時刻。
  final DateTime? now;

  static const String text = '本日休み';

  @override
  Widget build(BuildContext context) {
    if (!isClosedToday(event, now ?? DateTime.now())) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: scheme.onErrorContainer,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
