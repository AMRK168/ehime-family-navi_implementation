import 'package:flutter/material.dart';

import '../../../models/event_schedule.dart';
import '../../common/format/schedule_format.dart';
import '../submit_validators.dart';

/// 1日の時間帯(2つまで)の入力。「時間を追加」で開始 → 終了の順に時刻を選ぶ。チップの × で消す。
/// 終了が開始より前・時間帯の重なりは追加せず、理由を SnackBar で出す。
class TimeSlotsEditor extends StatelessWidget {
  const TimeSlotsEditor({
    super.key,
    required this.slots,
    required this.onChanged,
    this.enabled = true,
  });

  final List<TimeSlot> slots;
  final ValueChanged<List<TimeSlot>> onChanged;
  final bool enabled;

  static TimeOfDay _timeOf(String hhmm) {
    final m = TimeSlot.minutesOf(hhmm);
    return TimeOfDay(hour: m ~/ 60, minute: m % 60);
  }

  Future<void> _add(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final openInitial = slots.isEmpty
        ? const TimeOfDay(hour: 10, minute: 0)
        : _timeOf(slots.last.close);
    final open = await showTimePicker(
      context: context,
      initialTime: openInitial,
      helpText: '開始時刻',
    );
    if (open == null || !context.mounted) return;
    final closeInitial = open.hour < 17
        ? const TimeOfDay(hour: 17, minute: 0)
        : TimeOfDay(hour: 23, minute: open.minute);
    final close = await showTimePicker(
      context: context,
      initialTime: closeInitial,
      helpText: '終了時刻',
    );
    if (close == null) return;
    final slot = TimeSlot(
      open: TimeSlot.hhmmOf(open.hour, open.minute),
      close: TimeSlot.hhmmOf(close.hour, close.minute),
    );
    final next = [...slots, slot]
      ..sort((a, b) => a.openMinutes.compareTo(b.openMinutes));
    final error = validateSlots(next);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final s in slots)
          InputChip(
            label: Text(slotsText([s])),
            isEnabled: enabled,
            onDeleted: () => onChanged([...slots]..remove(s)),
            deleteButtonTooltipMessage: '時間帯を消す',
          ),
        if (slots.length < kMaxSlotsPerDay)
          TextButton.icon(
            onPressed: enabled ? () => _add(context) : null,
            icon: const Icon(Icons.add, size: 18),
            label: Text(slots.isEmpty ? '時間を追加' : '時間帯を追加'),
          ),
      ],
    );
  }
}
