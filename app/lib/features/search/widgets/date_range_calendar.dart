import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../search_providers.dart';

/// 日付/期間を選ぶカレンダー(日本語)。1回タップで単日、続けて別の日をタップで期間。
/// 月表示/週表示を切り替えられる(小さい画面で結果一覧の面積を確保するため)。
class DateRangeCalendar extends StatefulWidget {
  const DateRangeCalendar({
    super.key,
    required this.range,
    required this.onSelected,
  });

  final DateRange? range;

  /// [end] が null のときは単日。
  final void Function(DateTime start, DateTime? end) onSelected;

  @override
  State<DateRangeCalendar> createState() => _DateRangeCalendarState();
}

class _DateRangeCalendarState extends State<DateRangeCalendar>
    with AutomaticKeepAliveClientMixin {
  CalendarFormat _format = CalendarFormat.month;
  late DateTime _focused = widget.range?.from ?? DateTime.now();

  // 結果一覧と同じスクロールに入るため、画面外に出ても表示月と表示形式を保つ。
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final today = DateUtils.dateOnly(DateTime.now());
    final range = widget.range;
    final rangeEnd = range == null || range.isSingleDay ? null : range.to;

    return TableCalendar<void>(
      locale: 'ja_JP',
      firstDay: today,
      lastDay: DateTime(today.year + 2, today.month, today.day),
      focusedDay: _focused,
      calendarFormat: _format,
      availableCalendarFormats: const {
        CalendarFormat.month: '月表示',
        CalendarFormat.week: '週表示',
      },
      onFormatChanged: (f) => setState(() => _format = f),
      onPageChanged: (day) => _focused = day,
      startingDayOfWeek: StartingDayOfWeek.sunday,
      rangeSelectionMode: RangeSelectionMode.toggledOn,
      rangeStartDay: range?.from,
      rangeEndDay: rangeEnd,
      onRangeSelected: (start, end, focused) {
        setState(() => _focused = focused);
        if (start != null) widget.onSelected(start, end);
      },
      rowHeight: 44,
      headerStyle: const HeaderStyle(titleCentered: true),
      calendarStyle: CalendarStyle(
        todayDecoration: BoxDecoration(
          color: scheme.primaryContainer,
          shape: BoxShape.circle,
        ),
        todayTextStyle: TextStyle(color: scheme.onPrimaryContainer),
        rangeStartDecoration: BoxDecoration(
          color: scheme.primary,
          shape: BoxShape.circle,
        ),
        rangeEndDecoration: BoxDecoration(
          color: scheme.primary,
          shape: BoxShape.circle,
        ),
        rangeStartTextStyle: TextStyle(color: scheme.onPrimary),
        rangeEndTextStyle: TextStyle(color: scheme.onPrimary),
        rangeHighlightColor: scheme.primaryContainer,
        withinRangeTextStyle: TextStyle(color: scheme.onPrimaryContainer),
      ),
    );
  }
}
