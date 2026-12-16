import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../core/util/date_codec.dart';
import '../../models/event.dart';
import '../../repositories/repository_providers.dart';
import '../common/format/date_format.dart';
import '../schedule/schedule_providers.dart';
import 'reservation_window.dart';

/// 予約シートを開く。予約が成立したら true、閉じただけなら null/false を返す。
Future<bool?> showReservationSheet(
  BuildContext context, {
  required Event event,
  required String via,
  required ReservationWindow window,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ReservationSheet(event: event, via: via, window: window),
  );
}

/// 予約日を選んで予約するボトムシート。選べる日は [ReservationWindow] の範囲だけ。
class ReservationSheet extends ConsumerStatefulWidget {
  const ReservationSheet({
    super.key,
    required this.event,
    required this.via,
    required this.window,
  });

  final Event event;

  /// 一覧→詳細→予約まで引き回している経由(`AnalyticsVia`)。
  final String via;

  /// 予約できる範囲(`isAvailable` が true のもの)。
  final ReservationWindow window;

  @override
  ConsumerState<ReservationSheet> createState() => _ReservationSheetState();
}

class _ReservationSheetState extends ConsumerState<ReservationSheet> {
  late DateTime _selected = widget.window.first!;
  bool _submitting = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref
          .read(reservationRepositoryProvider)
          .create(eventId: widget.event.eventId, reservedDate: _selected);
      ref.read(analyticsProvider).log(AnalyticsEvents.reservationCreated, {
        AnalyticsKeys.eventId: widget.event.eventId,
        AnalyticsKeys.via: widget.via,
        AnalyticsKeys.reservedDate: formatYmd(_selected),
      });
      // スケジュール(S-07)・予定の一覧(S-08)・詳細の「予定に入れています」表示が取り直される。
      ref.invalidate(reservationsProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      // DUPLICATE_RESERVATION などはサーバーのメッセージがそのまま入る。
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final window = widget.window;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('行く日を選ぶ', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            widget.event.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            '選べる日: ${formatDateJa(window.first)} 〜 ${formatDateJa(window.last)}(お休みの日は選べません)',
            style: theme.textTheme.bodySmall,
          ),
          CalendarDatePicker(
            initialDate: _selected,
            firstDate: window.first!,
            lastDate: window.last!,
            selectableDayPredicate: window.isSelectable,
            onDateChanged: (d) => setState(() {
              _selected = d;
              _error = null;
            }),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('${formatDateJa(_selected)}を予定に入れる'),
          ),
        ],
      ),
    );
  }
}
