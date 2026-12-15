import 'package:flutter/material.dart';

import '../../../core/util/open_days.dart';
import '../../../models/event.dart';
import '../format/date_format.dart';

/// 丸い日付バッジ(`11/3`)。日付がなければ `—`。
///
/// [endDate] を渡すと、今日より前に始まって今日も続いているイベント(長期の展示など)は
/// 開始日の代わりに「開催中 / 〜1/18」を出す。開始日のままだと、終わったイベントに見えるため。
///
/// [recurring] が true(毎週・隔週などの決まりがある掲載)なら、次の開催日 [nextOpen] を「次回 / 12/20」で出す。
/// これからの開催日が無ければ「終了」。一覧カードは [DateBadge.ofEvent] を使う。
class DateBadge extends StatelessWidget {
  const DateBadge({
    super.key,
    required this.date,
    this.endDate,
    this.size = 52,
    this.now,
    this.recurring = false,
    this.nextOpen,
  });

  /// 一覧カード用。決まりがある掲載([hasRecurrenceRule])は次の開催日を出す。
  factory DateBadge.ofEvent(Event event, {double size = 52, DateTime? now}) {
    final recurring = hasRecurrenceRule(event);
    return DateBadge(
      date: event.startDate,
      endDate: event.endDate,
      size: size,
      now: now,
      recurring: recurring,
      nextOpen: recurring ? nextOpenDay(event, now ?? DateTime.now()) : null,
    );
  }

  final DateTime? date;
  final DateTime? endDate;
  final double size;

  /// 「今日」の基準(テスト用)。省略時は現在時刻。
  final DateTime? now;

  /// 決まりがある掲載か。true なら [nextOpen] を出す。
  final bool recurring;

  /// 次の開催日(今日を含む)。[recurring] で null なら「終了」。
  final DateTime? nextOpen;

  /// 「終了」の表示。
  static const String endedText = '終了';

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
    final ongoing =
        !recurring && isOngoing(date, endDate, now ?? DateTime.now());
    final next = recurring ? nextOpen : null;
    final ended = recurring && next == null;
    final twoLines = ongoing || next != null;
    final (Color background, Color foreground) = ongoing
        ? (scheme.tertiary, scheme.onTertiary)
        : ended
        ? (scheme.surfaceContainerHighest, scheme.onSurfaceVariant)
        : (scheme.primary, scheme.onPrimary);
    final text = ongoing
        ? '開催中\n〜${formatMonthDay(endDate)}'
        : next != null
        ? '次回\n${formatMonthDay(next)}'
        : ended
        ? endedText
        : formatMonthDay(date);
    final semantics = ongoing
        ? '開催中、${formatMonthDay(endDate)}まで'
        : next != null
        ? '次回の開催日 ${formatMonthDay(next)}'
        : ended
        ? '開催終了'
        : null;
    final style = TextStyle(
      color: foreground,
      // 2行(開催中 / 〜12/31)を円に収めるため、小さいバッジ(ホームのおすすめは44)では文字も小さくする。
      fontSize: twoLines ? (size < 50 ? 9.5 : 11) : (ended ? 12 : 14),
      fontWeight: FontWeight.w700,
      height: 1.15,
    );
    return Semantics(
      label: semantics,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: ExcludeSemantics(
          excluding: semantics != null,
          child: Text(text, textAlign: TextAlign.center, style: style),
        ),
      ),
    );
  }
}
