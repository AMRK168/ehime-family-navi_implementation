import 'package:flutter/material.dart';

import '../../domain/models/event.dart';

// ─── フィルター列挙型 ──────────────────────────────────────

/// イベントの予約状態フィルター（共通）
enum EventFilter { all, reserved, unreserved, noReservation }

/// 並び替えオプション（共通）
enum EventSortOption { dateAsc, dateDesc, category, title }

// ─── フィルタ＋ソートのロジック（純粋関数） ──────────────────────

/// フィルタリング
List<Event> applyEventFilter({
  required List<Event> events,
  required Set<String> reservedIds,
  required EventFilter filter,
}) {
  switch (filter) {
    case EventFilter.all:
      return events;
    case EventFilter.reserved:
      return events.where((e) => reservedIds.contains(e.id)).toList();
    case EventFilter.unreserved:
      return events
          .where((e) => e.requiresReservation && !reservedIds.contains(e.id))
          .toList();
    case EventFilter.noReservation:
      return events.where((e) => !e.requiresReservation).toList();
  }
}

/// 並び替え
List<Event> applyEventSort({
  required List<Event> events,
  required EventSortOption sortOption,
}) {
  final sorted = List<Event>.from(events);
  switch (sortOption) {
    case EventSortOption.dateAsc:
      sorted.sort((a, b) => a.dateTime.compareTo(b.dateTime));
    case EventSortOption.dateDesc:
      sorted.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    case EventSortOption.category:
      sorted.sort((a, b) => a.category.compareTo(b.category));
    case EventSortOption.title:
      sorted.sort((a, b) => a.title.compareTo(b.title));
  }
  return sorted;
}

// ─── 共通ウィジェット ──────────────────────────────────────────

/// フィルター＋並び替え共通ウィジェット
/// 各検索画面で再利用する。
class EventFilterSortWidget extends StatelessWidget {
  final EventFilter currentFilter;
  final EventSortOption currentSort;
  final ValueChanged<EventFilter> onFilterChanged;
  final ValueChanged<EventSortOption> onSortChanged;

  const EventFilterSortWidget({
    super.key,
    required this.currentFilter,
    required this.currentSort,
    required this.onFilterChanged,
    required this.onSortChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // フィルターチップ行
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: EventFilter.values.map((filter) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(_filterLabel(filter)),
                  selected: currentFilter == filter,
                  onSelected: (selected) {
                    onFilterChanged(selected ? filter : EventFilter.all);
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        // 並び替えドロップダウン行
        Row(
          children: [
            const Icon(Icons.sort, size: 18),
            const SizedBox(width: 4),
            const Text('並び替え:', style: TextStyle(fontSize: 13)),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButton<EventSortOption>(
                value: currentSort,
                isExpanded: true,
                underline: const SizedBox(),
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                items: EventSortOption.values.map((option) {
                  return DropdownMenuItem(
                    value: option,
                    child: Text(_sortLabel(option)),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) onSortChanged(value);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _filterLabel(EventFilter filter) {
    switch (filter) {
      case EventFilter.all:
        return '全て';
      case EventFilter.reserved:
        return '予約済み';
      case EventFilter.unreserved:
        return '未予約';
      case EventFilter.noReservation:
        return '予約不要';
    }
  }

  String _sortLabel(EventSortOption sort) {
    switch (sort) {
      case EventSortOption.dateAsc:
        return '日付順（近い順）';
      case EventSortOption.dateDesc:
        return '日付順（遠い順）';
      case EventSortOption.category:
        return 'カテゴリ順';
      case EventSortOption.title:
        return '名前順';
    }
  }
}

// ─── ステータスバッジウィジェット ──────────────────────────────────

/// イベントの予約状態バッジ（予約済/予約不要）
/// 各検索結果やカードで再利用する共通バッジウィジェット
class EventStatusBadge extends StatelessWidget {
  final bool isReserved;
  final bool requiresReservation;

  const EventStatusBadge({
    super.key,
    required this.isReserved,
    required this.requiresReservation,
  });

  @override
  Widget build(BuildContext context) {
    if (isReserved) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.green.shade200),
        ),
        child: Text(
          '予約済',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: Colors.green.shade700,
          ),
        ),
      );
    } else if (!requiresReservation) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '予約不要',
          style: TextStyle(
            fontSize: 10,
            color: Colors.grey.shade700,
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
