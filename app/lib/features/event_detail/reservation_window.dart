import 'package:flutter/material.dart';

import '../../core/util/open_days.dart';
import '../../models/event.dart';

/// 予約できる日付の範囲。
/// 「イベント期間 ∩ 今日以降 ∩ 掲載期限(displayDeadline)以内」のうち、開催日([isOpenOn])だけ選べる。
/// [first] は最初の開催日、[last] は最後の開催日。日付はすべて端末のローカル日付。
@immutable
class ReservationWindow {
  const ReservationWindow._({
    this.first,
    this.last,
    this.unavailableReason,
    this.event,
  });

  /// 選べる最初の日(最初の開催日)・最後の日。予約できないときは null。
  final DateTime? first;
  final DateTime? last;

  /// 予定に入れられない理由(ユーザーに見せる文)。入れられるときは null。
  final String? unavailableReason;

  final Event? event;

  bool get isAvailable => unavailableReason == null;

  /// その日を選べるか(範囲内の開催日)。`CalendarDatePicker.selectableDayPredicate` に渡す。
  bool isSelectable(DateTime day) {
    final f = first;
    final l = last;
    final e = event;
    if (f == null || l == null || e == null) return false;
    final d = dayOf(day);
    return !d.isBefore(f) && !d.isAfter(l) && isOpenOn(e, d);
  }

  factory ReservationWindow.of(Event event, DateTime now) {
    final span = eventSpanOf(event);
    if (span == null) {
      return const ReservationWindow._(
        unavailableReason: '開催日が未定のため、予定に入れられません',
      );
    }
    final today = DateUtils.dateOnly(now);
    if (today.isAfter(span.end)) {
      return const ReservationWindow._(
        unavailableReason: '開催が終了しているため、予定に入れられません',
      );
    }
    final from = span.start.isAfter(today) ? span.start : today;
    final deadlineRaw = event.displayDeadline;
    final deadline = deadlineRaw == null ? null : dayOf(deadlineRaw);
    final last = deadline != null && deadline.isBefore(span.end)
        ? deadline
        : span.end;
    if (from.isAfter(last)) {
      return const ReservationWindow._(
        unavailableReason: '掲載期限を過ぎているため、予定に入れられません',
      );
    }
    final firstOpen = nextOpenDay(event, from, until: last);
    // カレンダーは最初の開催日から最後の開催日まで(開催日の一覧がある掲載はその一覧の範囲)。
    final lastOpen = lastOpenDay(event, from, until: last);
    if (firstOpen == null || lastOpen == null) {
      return const ReservationWindow._(unavailableReason: '予定に入れられる開催日がありません');
    }
    return ReservationWindow._(first: firstOpen, last: lastOpen, event: event);
  }
}
