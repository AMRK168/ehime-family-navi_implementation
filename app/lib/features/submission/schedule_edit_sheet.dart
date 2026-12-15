import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../core/util/date_codec.dart';
import '../../core/util/open_days.dart';
import '../../models/event.dart';
import '../../models/event_recurrence.dart';
import '../../models/event_submission.dart';
import '../../repositories/repository_providers.dart';
import 'hours_draft.dart';
import 'listings_providers.dart';
import 'recurrence_draft.dart';
import 'widgets/schedule_section.dart';

/// 日程・お休みの変更シート(掲載者がすぐ反映できる範囲: 期間を縮める・開催日の決め方・時間・お休みの日)。
/// 変えた項目だけを `PUT /my-listings/{id}/schedule` で送る。
class ScheduleEditSheet extends ConsumerStatefulWidget {
  const ScheduleEditSheet({super.key, required this.event});

  final Event event;

  static const String extendNote =
      '期間を延ばす・日付を移すときは『運営への連絡』から申請してください';

  static Future<void> show(BuildContext context, Event event) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ScheduleEditSheet(event: event),
    );
  }

  @override
  ConsumerState<ScheduleEditSheet> createState() => _ScheduleEditSheetState();
}

class _ScheduleEditSheetState extends ConsumerState<ScheduleEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final ({DateTime start, DateTime end})? _span = eventSpanOf(
    widget.event,
  );
  late DateTime? _start = _span?.start;
  late DateTime? _end = _span?.end;
  late RecurrenceDraft _recurrence = RecurrenceDraft.fromRecurrence(
    widget.event.recurrence,
  );
  late HoursDraft _hours = HoursDraft.fromHours(widget.event.hours);
  late List<DateTime> _closed = [
    for (final d in widget.event.closedDates) dayOf(d),
  ];
  bool _saving = false;
  String? _error;

  static List<String> _ymd(List<DateTime> dates) =>
      (dates.map(formatYmd).toSet().toList()..sort());

  /// 変えた項目だけの差分。
  SchedulePatch _patch() {
    final span = _span!;
    final hours = _hours.toHours();
    final closedChanged =
        _ymd(_closed).join(',') != _ymd(widget.event.closedDates).join(',');
    final recurrence = _recurrence.toRecurrence();
    final current = widget.event.recurrence ?? const EventRecurrence.daily();
    return SchedulePatch(
      startDate: _start != null && _start != span.start ? _start : null,
      endDate: _end != null && _end != span.end ? _end : null,
      hours: hours != widget.event.hours ? hours : null,
      closedDates: closedChanged ? _closed : null,
      recurrence: recurrence != current ? recurrence : null,
    );
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final patch = _patch();
    if (patch.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    // await をまたいで使うものは先に取り出す(シートが閉じられても完了できるように)。
    final container = ProviderScope.containerOf(context);
    final repository = ref.read(businessRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final eventId = widget.event.eventId;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await repository.updateSchedule(eventId, patch);
      container.invalidate(myListingsProvider);
      analytics.log(AnalyticsEvents.listingEdited, {
        AnalyticsKeys.eventId: eventId,
      });
      messenger.showSnackBar(const SnackBar(content: Text('日程を更新しました')));
      if (mounted) navigator.pop();
    } on ApiException catch (e) {
      if (isNotBusiness(e)) {
        if (mounted) navigator.pop();
        revokeBusiness(container, messenger);
        return;
      }
      if (!mounted) return;
      // 期間を延ばした(400)・取り下げ済み(409)などはサーバーの文言をそのまま出す。
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final span = _span;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('日程・お休みを変更', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              widget.event.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              ScheduleEditSheet.extendNote,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 16),
            if (span == null)
              const Text('開催日が未定のため、日程を変更できません。運営への連絡から申請してください')
            else
              ScheduleSection(
                start: _start,
                end: _end,
                recurrence: _recurrence,
                hours: _hours,
                closedDates: _closed,
                enabled: !_saving,
                // 今の開催期間の中でだけ選べる(縮めることだけできる)。
                firstDate: span.start,
                lastDate: span.end,
                endLabel: '終了日',
                endClearable: false,
                // 急な事情で残りを全部お休みにするのは認める(サーバーも同じ)。
                allowAllClosed: true,
                onStartChanged: (v) => setState(() => _start = v),
                onEndChanged: (v) => setState(() => _end = v),
                onRecurrenceChanged: (v) => setState(() => _recurrence = v),
                onHoursChanged: (v) => setState(() => _hours = v),
                onClosedDatesChanged: (v) => setState(() => _closed = v),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving || span == null ? null : _save,
              child: _saving
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: theme.colorScheme.onPrimary,
                      ),
                    )
                  : const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }
}
