import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../models/reservation.dart';
import '../schedule_providers.dart';

/// 月次カレンダー。予約のある日にマーカーを出し、タップで選択日を切り替える。
/// 色は全て Theme から取る。
class CalendarView extends ConsumerStatefulWidget {
  const CalendarView({super.key});

  @override
  ConsumerState<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends ConsumerState<CalendarView> {
  DateTime _focusedDay = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final selected = ref.watch(selectedDayProvider);
    final byDay =
        ref.watch(reservationsByDayProvider).value ??
        const <DateTime, List<Reservation>>{};
    final baseText = TextStyle(color: scheme.onSurface);
    final dimText = TextStyle(color: scheme.onSurface.withValues(alpha: 0.4));

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: TableCalendar<Reservation>(
          locale: 'ja_JP',
          firstDay: DateTime.utc(2020, 1, 1),
          lastDay: DateTime.utc(2035, 12, 31),
          focusedDay: _focusedDay,
          startingDayOfWeek: StartingDayOfWeek.sunday,
          availableCalendarFormats: const {CalendarFormat.month: '月'},
          selectedDayPredicate: (day) => isSameDay(day, selected),
          eventLoader: (day) => byDay[dayKey(day)] ?? const [],
          onDaySelected: (selectedDay, focusedDay) {
            ref.read(selectedDayProvider.notifier).select(selectedDay);
            setState(() => _focusedDay = focusedDay);
          },
          onPageChanged: (focusedDay) => _focusedDay = focusedDay,
          headerStyle: HeaderStyle(
            formatButtonVisible: false,
            titleCentered: true,
            titleTextStyle: textTheme.titleMedium ?? baseText,
            leftChevronIcon: Icon(Icons.chevron_left, color: scheme.onSurface),
            rightChevronIcon: Icon(
              Icons.chevron_right,
              color: scheme.onSurface,
            ),
          ),
          daysOfWeekStyle: DaysOfWeekStyle(
            weekdayStyle: baseText,
            weekendStyle: baseText,
          ),
          calendarStyle: CalendarStyle(
            defaultTextStyle: baseText,
            weekendTextStyle: baseText,
            holidayTextStyle: baseText,
            outsideTextStyle: dimText,
            todayTextStyle: TextStyle(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
            ),
            selectedTextStyle: TextStyle(
              color: scheme.onPrimary,
              fontWeight: FontWeight.w700,
            ),
            todayDecoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            selectedDecoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            markerDecoration: BoxDecoration(
              color: scheme.secondary,
              shape: BoxShape.circle,
            ),
            markersMaxCount: 1,
          ),
        ),
      ),
    );
  }
}
