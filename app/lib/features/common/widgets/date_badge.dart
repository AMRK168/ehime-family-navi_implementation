import 'package:flutter/material.dart';

import '../format/date_format.dart';

/// 丸い日付バッジ(`11/3`)。日付がなければ `—`。
///
/// [endDate] を渡すと、今日より前に始まって今日も続いているイベント(長期の展示など)は
/// 開始日の代わりに「開催中 / 〜1/18」を出す。開始日のままだと、終わったイベントに見えるため。
class DateBadge extends StatelessWidget {
  const DateBadge({
    super.key,
    required this.date,
    this.endDate,
    this.size = 52,
    this.now,
  });

  final DateTime? date;
  final DateTime? endDate;
  final double size;

  /// 「今日」の基準(テスト用)。省略時は現在時刻。
  final DateTime? now;

  /// 開始日が今日より前で、終了日が今日以降なら true(端末のローカル日付で判定)。
  static bool isOngoing(DateTime? start, DateTime? end, DateTime now) {
    if (start == null || end == null) return false;
    final today = _day(now);
    return _day(start.toLocal()).isBefore(today) &&
        !_day(end.toLocal()).isBefore(today);
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ongoing = isOngoing(date, endDate, now ?? DateTime.now());
    final style = TextStyle(
      color: scheme.onPrimary,
      // 2行(開催中 / 〜12/31)を円に収めるため、小さいバッジ(ホームのおすすめは44)では文字も小さくする。
      fontSize: ongoing ? (size < 50 ? 9.5 : 11) : 14,
      fontWeight: FontWeight.w700,
      height: 1.15,
    );
    return Semantics(
      label: ongoing ? '開催中、${formatMonthDay(endDate)}まで' : null,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ongoing ? scheme.tertiary : scheme.primary,
          shape: BoxShape.circle,
        ),
        child: ExcludeSemantics(
          excluding: ongoing,
          child: Text(
            ongoing
                ? '開催中\n〜${formatMonthDay(endDate)}'
                : formatMonthDay(date),
            textAlign: TextAlign.center,
            style: ongoing ? style.copyWith(color: scheme.onTertiary) : style,
          ),
        ),
      ),
    );
  }
}
