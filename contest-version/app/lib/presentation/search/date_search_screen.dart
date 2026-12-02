import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../bulletin/event_detail_screen.dart';
import '../widgets/event_filter_sort_widget.dart';

/// 日付で絞る検索画面
/// カレンダーで開始日と終了日を範囲指定し、その期間内のイベントを表示する。
/// フィルター＋並び替え＋予約済/予約不要バッジ＋シェブロンアイコン対応。
class DateSearchScreen extends ConsumerStatefulWidget {
  const DateSearchScreen({super.key});

  @override
  ConsumerState<DateSearchScreen> createState() => _DateSearchScreenState();
}

class _DateSearchScreenState extends ConsumerState<DateSearchScreen> {
  /// 選択された範囲の開始日
  DateTime? _rangeStart;

  /// 選択された範囲の終了日
  DateTime? _rangeEnd;

  /// カレンダーのフォーカス日
  DateTime _focusedDay = DateTime.now();

  /// フィルター＋並び替え状態
  EventFilter _currentFilter = EventFilter.all;
  EventSortOption _currentSort = EventSortOption.dateAsc;

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(eventsProvider);
    final reservedIds = ref.watch(reservedEventIdsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('日付で絞る'), centerTitle: true),
      body: Column(
        children: [
          // カレンダーUI
          _buildCalendar(),
          const Divider(height: 1),
          // フィルター＋並び替え
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: EventFilterSortWidget(
              currentFilter: _currentFilter,
              currentSort: _currentSort,
              onFilterChanged: (f) => setState(() => _currentFilter = f),
              onSortChanged: (s) => setState(() => _currentSort = s),
            ),
          ),
          const SizedBox(height: 8),
          // イベント結果リスト
          Expanded(
            child: eventsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('エラーが発生しました: $e')),
              data: (events) => _buildEventList(events, reservedIds),
            ),
          ),
        ],
      ),
    );
  }

  /// カレンダーウィジェット
  Widget _buildCalendar() {
    return TableCalendar<Event>(
      locale: 'ja_JP',
      firstDay: DateTime.utc(2020, 1, 1),
      lastDay: DateTime.utc(2030, 12, 31),
      focusedDay: _focusedDay,
      rangeSelectionMode: RangeSelectionMode.toggledOn,
      rangeStartDay: _rangeStart,
      rangeEndDay: _rangeEnd,
      onRangeSelected: (start, end, focusedDay) {
        setState(() {
          _rangeStart = start;
          _rangeEnd = end;
          _focusedDay = focusedDay;
        });
      },
      onPageChanged: (focusedDay) {
        _focusedDay = focusedDay;
      },
      headerStyle: const HeaderStyle(
        formatButtonVisible: false,
        titleCentered: true,
      ),
      calendarStyle: CalendarStyle(
        rangeHighlightColor: Theme.of(context).colorScheme.primaryContainer,
        rangeStartDecoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          shape: BoxShape.circle,
        ),
        rangeEndDecoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          shape: BoxShape.circle,
        ),
        todayDecoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.5),
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  /// 日付範囲でフィルタリングしたイベントリスト
  Widget _buildEventList(List<Event> allEvents, Set<String> reservedIds) {
    if (_rangeStart == null || _rangeEnd == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.calendar_month_outlined,
              size: 120,
              color: Colors.grey.shade300,
            ),
            const SizedBox(height: 16),
            const Text(
              'カレンダーで日付範囲を選択してください',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    // 範囲内のイベントをフィルタリング
    var filteredEvents = allEvents.where((event) {
      return event.dateTime.isAfter(
            _rangeStart!.subtract(const Duration(days: 1)),
          ) &&
          event.dateTime.isBefore(_rangeEnd!.add(const Duration(days: 1)));
    }).toList();

    // 予約状態フィルター適用
    filteredEvents = applyEventFilter(
      events: filteredEvents,
      reservedIds: reservedIds,
      filter: _currentFilter,
    );

    // 並び替え適用
    filteredEvents = applyEventSort(
      events: filteredEvents,
      sortOption: _currentSort,
    );

    if (filteredEvents.isEmpty) {
      return const Center(
        child: Text(
          '選択された期間にイベントはありません',
          style: TextStyle(fontSize: 16, color: Colors.grey),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: filteredEvents.length,
      itemBuilder: (context, index) {
        final event = filteredEvents[index];
        final isReserved = reservedIds.contains(event.id);
        return _buildEventCard(context, event, isReserved);
      },
    );
  }

  /// イベントカード（バッジ＋シェブロン付き）
  Widget _buildEventCard(BuildContext context, Event event, bool isReserved) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => EventDetailScreen(event: event)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // イベント情報
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // タイトル + バッジ
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            event.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        // 予約済/予約不要バッジ
                        EventStatusBadge(
                          isReserved: isReserved,
                          requiresReservation: event.requiresReservation,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${event.dateTime.year}年${event.dateTime.month}月${event.dateTime.day}日',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      event.category,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              // シェブロン（>）アイコン: タップ可能であることを示す
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
