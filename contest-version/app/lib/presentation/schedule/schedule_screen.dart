import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../bulletin/event_detail_screen.dart';

/// スケジュール画面
/// カレンダー形式で予約済みイベントのみを表示する。
/// reservedEventIdsProvider と allEventsProvider を使用して動的にデータ取得。
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  CalendarFormat _calendarFormat = CalendarFormat.month;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  /// 日付をキーとした予約済みイベントMapを動的生成する
  Map<DateTime, List<Event>> _buildEventsByDate(List<Event> reservedEvents) {
    final Map<DateTime, List<Event>> eventsByDate = {};
    for (final event in reservedEvents) {
      // 日付部分のみで正規化（時間情報を除去）
      final normalizedDate = DateTime(
        event.dateTime.year,
        event.dateTime.month,
        event.dateTime.day,
      );
      eventsByDate.putIfAbsent(normalizedDate, () => []).add(event);
    }
    return eventsByDate;
  }

  /// 指定日のイベントリストを取得する
  List<Event> _getEventsForDay(
    DateTime day,
    Map<DateTime, List<Event>> eventsByDate,
  ) {
    final normalizedDay = DateTime(day.year, day.month, day.day);
    return eventsByDate[normalizedDay] ?? [];
  }

  @override
  Widget build(BuildContext context) {
    // 予約済みイベントIDセットを監視
    final reservedIds = ref.watch(reservedEventIdsProvider);
    // 全イベント一覧を監視
    final allEventsAsync = ref.watch(allEventsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('スケジュール'),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {},
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE8FF), Color(0xFFFFF0F5), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.3, 1.0],
          ),
        ),
        child: SafeArea(
          child: allEventsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stack) => Center(child: Text('エラーが発生しました: $error')),
            data: (allEvents) {
              // 予約済みイベントのみ抽出
              final reservedEvents = allEvents
                  .where((e) => reservedIds.contains(e.id))
                  .toList();
              // 日付→イベントリストのMapを動的生成
              final eventsByDate = _buildEventsByDate(reservedEvents);

              return Column(
                children: [
                  // カレンダー（白カード内）
                  Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFF0ECF8)),
                    ),
                    child: TableCalendar<Event>(
                      locale: 'ja_JP',
                      firstDay: DateTime(2026, 1, 1),
                      lastDay: DateTime(2027, 12, 31),
                      focusedDay: _focusedDay,
                      calendarFormat: _calendarFormat,
                      selectedDayPredicate: (day) =>
                          isSameDay(_selectedDay, day),
                      eventLoader: (day) => _getEventsForDay(day, eventsByDate),
                      onDaySelected: (selectedDay, focusedDay) {
                        setState(() {
                          _selectedDay = selectedDay;
                          _focusedDay = focusedDay;
                        });
                      },
                      onFormatChanged: (format) {
                        setState(() {
                          _calendarFormat = format;
                        });
                      },
                      calendarStyle: CalendarStyle(
                        // 選択日: 紫丸
                        selectedDecoration: const BoxDecoration(
                          color: Color(0xFF7B61FF),
                          shape: BoxShape.circle,
                        ),
                        selectedTextStyle: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        // 今日: 淡い紫丸
                        todayDecoration: BoxDecoration(
                          color: const Color(
                            0xFF7B61FF,
                          ).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        todayTextStyle: const TextStyle(
                          color: Color(0xFF7B61FF),
                          fontWeight: FontWeight.w700,
                        ),
                        // マーカー: 小さい紫ドット
                        markerDecoration: const BoxDecoration(
                          color: Color(0xFF7B61FF),
                          shape: BoxShape.circle,
                        ),
                        markerSize: 5,
                        // デフォルトの週末スタイル（日曜用 — 赤）
                        weekendTextStyle: const TextStyle(
                          color: Color(0xFFE53935),
                        ),
                        // デフォルト日
                        defaultTextStyle: const TextStyle(
                          color: Color(0xFF1A1A2E),
                        ),
                        outsideTextStyle: TextStyle(
                          color: Colors.grey.shade300,
                        ),
                      ),
                      daysOfWeekStyle: const DaysOfWeekStyle(
                        weekdayStyle: TextStyle(
                          color: Color(0xFF4A4A6A),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        weekendStyle: TextStyle(
                          color: Color(0xFFE53935),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      headerStyle: HeaderStyle(
                        formatButtonVisible: true,
                        titleCentered: true,
                        titleTextStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1A1A2E),
                        ),
                        formatButtonDecoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFF0ECF8)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        formatButtonTextStyle: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF4A4A6A),
                        ),
                        leftChevronIcon: const Icon(
                          Icons.chevron_left,
                          color: Color(0xFF1A1A2E),
                        ),
                        rightChevronIcon: const Icon(
                          Icons.chevron_right,
                          color: Color(0xFF1A1A2E),
                        ),
                      ),
                      calendarBuilders: CalendarBuilders(
                        // 曜日ヘッダー: 土曜を青、日曜を赤
                        dowBuilder: (context, day) {
                          final weekdayNames = [
                            '月',
                            '火',
                            '水',
                            '木',
                            '金',
                            '土',
                            '日',
                          ];
                          final text = weekdayNames[day.weekday - 1];
                          Color color;
                          if (day.weekday == DateTime.saturday) {
                            color = const Color(0xFF1976D2); // 青
                          } else if (day.weekday == DateTime.sunday) {
                            color = const Color(0xFFE53935); // 赤
                          } else {
                            color = const Color(0xFF4A4A6A);
                          }
                          return Center(
                            child: Text(
                              text,
                              style: TextStyle(
                                color: color,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        },
                        // 土曜日を青で表示
                        defaultBuilder: (context, day, focusedDay) {
                          if (day.weekday == DateTime.saturday) {
                            return Center(
                              child: Text(
                                '${day.day}',
                                style: const TextStyle(
                                  color: Color(0xFF1976D2),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            );
                          }
                          return null;
                        },
                      ),
                    ),
                  ),
                  // 選択日の予定リスト
                  Expanded(
                    child: _selectedDay == null
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.calendar_today,
                                  size: 48,
                                  color: const Color(
                                    0xFF7B61FF,
                                  ).withValues(alpha: 0.3),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  '日付を選択してください',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1A1A2E),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '予定を確認・追加する日付を選択しましょう',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey.shade500,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : _buildEventList(eventsByDate),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// 選択された日のイベントリストを構築する
  Widget _buildEventList(Map<DateTime, List<Event>> eventsByDate) {
    final events = _getEventsForDay(_selectedDay!, eventsByDate);
    if (events.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.event_available, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 8),
            Text(
              '${DateFormat('M月d日').format(_selectedDay!)}の予定はありません',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: events.length,
      itemBuilder: (context, index) {
        final event = events[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.green.shade100,
              child: Icon(Icons.check_circle, color: Colors.green),
            ),
            title: Text(event.title),
            subtitle: Text(
              '${event.dateTime.hour}:${event.dateTime.minute.toString().padLeft(2, '0')}',
            ),
            // シェブロンアイコンで詳細遷移を示す
            trailing: const Icon(Icons.chevron_right),
            // タップでイベント詳細画面へ遷移
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EventDetailScreen(event: event),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
