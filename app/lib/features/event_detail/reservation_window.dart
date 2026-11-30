import 'package:flutter/material.dart';

import '../../models/event.dart';

/// 予約できる日付の範囲。
/// 「イベント期間 ∩ 今日以降 ∩ 掲載期限(displayDeadline)以内」。日付はすべて端末のローカル日付。
@immutable
class ReservationWindow {
  const ReservationWindow._({this.first, this.last, this.unavailableReason});

  /// 選べる最初の日・最後の日。予約できないときは null。
  final DateTime? first;
  final DateTime? last;

  /// 予約できない理由(ユーザーに見せる文)。予約できるときは null。
  final String? unavailableReason;

  bool get isAvailable => unavailableReason == null;

  static DateTime _day(DateTime d) =>
      DateUtils.dateOnly(d.isUtc ? d.toLocal() : d);

  factory ReservationWindow.of(Event event, DateTime now) {
    final startRaw = event.startDate;
    if (startRaw == null) {
      return const ReservationWindow._(unavailableReason: '開催日が未定のため、予約できません');
    }
    final today = DateUtils.dateOnly(now);
    final start = _day(startRaw);
    var end = event.endDate == null ? start : _day(event.endDate!);
    if (end.isBefore(start)) end = start;
    if (today.isAfter(end)) {
      return const ReservationWindow._(
        unavailableReason: '開催が終了しているため、予約できません',
      );
    }
    final first = start.isAfter(today) ? start : today;
    final deadlineRaw = event.displayDeadline;
    final deadline = deadlineRaw == null ? null : _day(deadlineRaw);
    final last = deadline != null && deadline.isBefore(end) ? deadline : end;
    if (first.isAfter(last)) {
      return const ReservationWindow._(unavailableReason: '予約の受付期限を過ぎています');
    }
    return ReservationWindow._(first: first, last: last);
  }
}
