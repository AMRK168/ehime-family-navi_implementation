import 'package:flutter/material.dart';

import '../../../core/util/open_days.dart';
import '../../common/format/recurrence_format.dart';

/// 日付のチップ並びと「〜を追加」ボタン(お休みの日・開催日を選ぶ で共用)。
/// 追加は [firstDate]〜[lastDate] の中で、まだ選んでいない日([isCandidate] があればそれに合う日)だけ選べる。
/// [firstDate] / [lastDate] が null の間(開始日が未入力)は追加できない。
class DateChipsEditor extends StatelessWidget {
  const DateChipsEditor({
    super.key,
    required this.dates,
    required this.onChanged,
    required this.firstDate,
    required this.lastDate,
    required this.addLabel,
    required this.pickerHelpText,
    required this.deleteTooltip,
    this.addIcon = Icons.event_outlined,
    this.isCandidate,
    this.enabled = true,
  });

  final List<DateTime> dates;
  final ValueChanged<List<DateTime>> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String addLabel;
  final String pickerHelpText;
  final String deleteTooltip;
  final IconData addIcon;
  final bool Function(DateTime day)? isCandidate;
  final bool enabled;

  bool _selectable(DateTime d) =>
      !dates.any((c) => isSameDay(c, d)) && (isCandidate?.call(d) ?? true);

  Future<void> _add(BuildContext context, DateTime first, DateTime last) async {
    DateTime? initial;
    for (var d = first; !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) {
      if (_selectable(d)) {
        initial = d;
        break;
      }
    }
    if (initial == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('追加できる日がありません')),
      );
      return;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      selectableDayPredicate: _selectable,
      helpText: pickerHelpText,
    );
    if (picked == null) return;
    onChanged([...dates, dayOf(picked)]..sort());
  }

  @override
  Widget build(BuildContext context) {
    final first = firstDate == null ? null : dayOf(firstDate!);
    final last = lastDate == null ? null : dayOf(lastDate!);
    final canAdd = enabled && first != null && last != null && !last.isBefore(first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final d in dates)
              InputChip(
                label: Text(formatOpenDay(d)),
                isEnabled: enabled,
                onDeleted: () =>
                    onChanged([...dates]..removeWhere((c) => isSameDay(c, d))),
                deleteButtonTooltipMessage: deleteTooltip,
              ),
            TextButton.icon(
              onPressed: canAdd ? () => _add(context, first, last) : null,
              icon: Icon(addIcon, size: 18),
              label: Text(addLabel),
            ),
          ],
        ),
        if (first == null)
          Text('先に開始日を選んでください', style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
